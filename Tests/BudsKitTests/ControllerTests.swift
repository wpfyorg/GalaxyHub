import Foundation
import Testing
@testable import BudsKit

/// A `BudsLink` that records outgoing bytes and lets a test deliver
/// device-originated frames to the controller.
private final class FakeLink: BudsLink, @unchecked Sendable {
    var onData: (([UInt8]) -> Void)?
    var onClosed: ((String) -> Void)?
    var onLog: ((String) -> Void)?

    var sent: [UInt8] = []
    var connectAddress: String?
    private(set) var disconnectCount = 0
    private var connectedDevice: ConnectedDevice

    init(device: ConnectedDevice) {
        self.connectedDevice = device
    }

    func connect(address: String, preferredModel: DeviceModel?,
                 completion: @escaping (Result<ConnectedDevice, Error>) -> Void) {
        connectAddress = address
        completion(.success(connectedDevice))
    }

    func send(_ bytes: [UInt8], completion: ((Error?) -> Void)?) {
        sent.append(contentsOf: bytes)
        completion?(nil)
    }

    func disconnect() { disconnectCount += 1 }

    /// Encodes a device-to-host frame and pushes it through `onData`.
    func push(id: UInt8, payload: [UInt8], style: FrameStyle = .modern) {
        guard let bytes = SPPCodec.encode(id: id, payload: payload, style: style, response: true) else { return }
        onData?(bytes)
    }

    func frames(style: FrameStyle = .modern) -> [SPPFrame] {
        var buffer = sent
        return SPPCodec.extractFrames(from: &buffer, style: style)
    }

    func payloads(for id: UInt8, style: FrameStyle = .modern) -> [[UInt8]] {
        frames(style: style).filter { $0.id == id }.map(\.payload)
    }
}

private let testAddress = "AA:BB:CC:DD:EE:FF"

private func device(model: DeviceModel, address: String = testAddress) -> ConnectedDevice {
    ConnectedDevice(address: address, name: model.displayName, model: model,
                    serviceName: "GEARMANAGER", serviceUUID: "2e73a4ad-332d-41fc-90e2-16bef06523f2")
}

/// A fresh, isolated settings store; `remember` mirrors the user toggle.
@MainActor
private func makeController(remember: Bool = false) -> (BudsController, SettingsStore) {
    let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
    let store = SettingsStore(defaults: defaults)
    store.rememberSettings = remember
    store.autoReconnect = false
    let controller = BudsController(store: store)
    controller.autoReconnect = false
    controller.rememberSettings = remember
    return (controller, store)
}

/// The 61-byte Buds3 Pro extended status used by `DemoTransport.emitExtendedStatus`.
private func buds3ProExtendedStatus() -> [UInt8] {
    [
        4, 8, 82, 84, 1, 0, 0x11, 96, 0, 3, 0xFF, 0x52,
        1, 0, 0x54, 0x01, 0x54, 0x01, 2, 0, 4, 0x99, 0, 4,
        1, 0x10, 1, 1, 1, 0, 0x11, 2, 0, 1, 0, 1, 0, 0,
        1, 0, 0, 0, 0, 0, 1, 0, 1, 1, 0, 1, 0, 1, 0, 1,
        1, 1, 1, 0, 0, 1, 0
    ]
}

// MARK: ACK handling

@Test @MainActor func acknowledgementUpdatesState() {
    let (controller, _) = makeController()
    let link = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    controller.connect(address: testAddress, transport: link)
    #expect(controller.link == .connected)

    link.push(id: MsgID.acknowledgement, payload: [MsgID.noiseControls, UInt8(NoiseMode.ambient.rawValue)])
    #expect(controller.noiseMode == .ambient)

    link.push(id: MsgID.acknowledgement, payload: [MsgID.customizeAmbient, 1, 2, 1, 3])
    #expect(controller.ambientCustomEnabled == true)
    #expect(controller.ambientCustomLeft == 2)
    #expect(controller.ambientCustomRight == 1)
    #expect(controller.ambientTone == 3)

    link.push(id: MsgID.acknowledgement, payload: [MsgID.setSidetone, 1])
    #expect(controller.sidetone == true)
}

// MARK: Remember settings

@Test @MainActor func restoresRememberedSettingsOnce() {
    let (controller, store) = makeController(remember: true)
    store.update(for: testAddress) {
        $0.noiseMode = NoiseMode.ambient.rawValue
        $0.sidetone = false
        $0.ambientCustomEnabled = true
        $0.ambientCustomLeft = 2
        $0.ambientCustomRight = 2
        $0.ambientTone = 4
    }
    let link = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    controller.connect(address: testAddress, transport: link)
    link.sent.removeAll()

    link.push(id: MsgID.extendedStatusUpdated, payload: buds3ProExtendedStatus())

    #expect(link.payloads(for: MsgID.noiseControls) == [[UInt8(NoiseMode.ambient.rawValue)]])
    #expect(link.payloads(for: MsgID.customizeAmbient) == [[1, 2, 2, 4]])
    #expect(link.payloads(for: MsgID.setSidetone) == [[0]])

    // The status now matches the saved values, so a second status re-sends nothing.
    let restoredCount = link.frames().count
    link.push(id: MsgID.extendedStatusUpdated, payload: buds3ProExtendedStatus())
    #expect(link.frames().count == restoredCount)
}

@Test @MainActor func basicStatusDoesNotConsumeRestore() {
    let (controller, store) = makeController(remember: true)
    store.update(for: testAddress) { $0.sidetone = false }
    let link = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    controller.connect(address: testAddress, transport: link)
    link.sent.removeAll()

    // Basic status carries no sound settings, so nothing may be compared yet.
    link.push(id: MsgID.statusUpdated, payload: [4, 80, 75, 1, 1, 0x11, 60, 0])
    #expect(link.payloads(for: MsgID.setSidetone).isEmpty)

    // The extended status reports sidetone on; the saved "off" is restored.
    link.push(id: MsgID.extendedStatusUpdated, payload: buds3ProExtendedStatus())
    #expect(link.payloads(for: MsgID.setSidetone) == [[0]])
}

@Test @MainActor func liveBuds3ProStatusShowsAncAndAmbientCycle() {
    let (controller, _) = makeController()
    let link = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    controller.connect(address: testAddress, transport: link)
    link.push(id: MsgID.extendedStatusUpdated, payload: buds3ProExtendedStatus())

    let both = NoiseCycleModes([.anc, .ambient])
    #expect(controller.cycleBitsLeft == both.rawValue)
    #expect(controller.cycleBitsRight == both.rawValue)
    #expect(controller.noiseCycleCapability?.isValid(both) == true)
}

@Test @MainActor func doesNotRestoreWhenDisabled() {
    let (controller, _) = makeController(remember: false)
    let link = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    controller.connect(address: testAddress, transport: link)
    link.sent.removeAll()

    link.push(id: MsgID.extendedStatusUpdated, payload: buds3ProExtendedStatus())
    #expect(link.sent.isEmpty)
}

// MARK: Model override precedence

@Test @MainActor func modelOverridePrecedence() {
    // Saved override wins over both the parameter and the detected model.
    let (c1, s1) = makeController()
    s1.update(for: testAddress) { $0.modelOverride = DeviceModelID.buds2.rawValue }
    let l1 = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    c1.connect(address: testAddress, modelOverride: DeviceCatalog.model(for: .buds3), transport: l1)
    #expect(c1.model?.id == .buds2)
    #expect(c1.detectedModel?.id == .buds3Pro)

    // The parameter wins over the detected model.
    let (c2, _) = makeController()
    let l2 = FakeLink(device: device(model: DeviceCatalog.model(for: .buds3Pro)))
    c2.connect(address: testAddress, modelOverride: DeviceCatalog.model(for: .buds3), transport: l2)
    #expect(c2.model?.id == .buds3)

    // Nothing overrides, so the detected model is used.
    let (c3, _) = makeController()
    let l3 = FakeLink(device: device(model: DeviceCatalog.model(for: .buds2Pro)))
    c3.connect(address: testAddress, transport: l3)
    #expect(c3.model?.id == .buds2Pro)
}

// MARK: Demo lifecycle

@Test @MainActor func demoLifecycle() async throws {
    let (controller, _) = makeController()
    controller.connectDemo()
    try await Task.sleep(nanoseconds: 900_000_000)
    #expect(controller.link == .connected)
    #expect(controller.isDemo == true)
    #expect(controller.model?.id == .buds3Pro)
    #expect(controller.noiseMode == .anc)

    // Reconnecting while still in demo stays in demo mode.
    controller.reconnect()
    try await Task.sleep(nanoseconds: 900_000_000)
    #expect(controller.isDemo == true)
    #expect(controller.model?.id == .buds3Pro)

    controller.disconnect()
    #expect(controller.link == .idle)
    #expect(controller.isDemo == false)
    #expect(controller.address == nil)
}

// MARK: Settings store

@Test @MainActor func settingsStoreRoundTripAndForget() {
    let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
    let store = SettingsStore(defaults: defaults)
    store.update(for: "AA:BB") {
        $0.noiseMode = 2
        $0.sidetone = true
        $0.ambientTone = 3
    }
    #expect(store.state(for: "aa-bb").noiseMode == 2)
    #expect(store.state(for: "aa:bb").sidetone == true)
    #expect(store.state(for: "AA:BB").ambientTone == 3)

    store.lastAddress = "AA:BB"
    store.forget(address: "aa-bb")
    #expect(store.lastAddress == nil)
    #expect(store.state(for: "AA:BB").noiseMode == nil)
    #expect(store.state(for: "aa-bb").sidetone == nil)
}

// MARK: Setter gating

@Test @MainActor func unsupportedSettersSendNothing() {
    let (controller, _) = makeController()
    let link = FakeLink(device: device(model: DeviceCatalog.model(for: .buds)))
    controller.connect(address: testAddress, transport: link)
    #expect(controller.model?.id == .buds)
    link.sent.removeAll()

    controller.setSidetone(true)
    controller.setAmbientCustom(enabled: true, left: 1, right: 1, tone: 2)
    controller.setNoiseCycle(left: NoiseCycleModes.anc.rawValue, right: NoiseCycleModes.off.rawValue)
    #expect(link.sent.isEmpty)
}

// MARK: Noise cycle codec

@Test func noiseCycleCodecPerModel() {
    let buds4 = DeviceCatalog.model(for: .buds4)
    let buds3Pro = DeviceCatalog.model(for: .buds3Pro)
    let budsPro = DeviceCatalog.model(for: .budsPro)
    let buds2 = DeviceCatalog.model(for: .buds2)

    // Buds4: canonical bitmask byte per side.
    let encoded4 = NoiseCycleCodec.encode(left: [.anc, .off], right: [.ambient, .off], model: buds4, revision: 0)
    #expect(encoded4 == [NoiseCycleModes.anc.union(.off).rawValue, NoiseCycleModes.ambient.union(.off).rawValue])
    let decoded4 = NoiseCycleCodec.decode(echo: [0x0C, 0x05], model: buds4)
    #expect(decoded4?.left == [.anc, .off])
    #expect(decoded4?.right == [.ambient, .off])
    let status4 = NoiseCycleCodec.decode(statusByte: 0xC5, model: buds4, revision: 0)
    #expect(status4.left == [.anc, .off])
    #expect(status4.right == [.ambient, .off])

    // Buds3 Pro: one byte per side, ANC+Off = 12, Ambient+Off = 4.
    #expect(NoiseCycleCodec.encode(left: [.anc, .off], right: [.ambient, .off], model: buds3Pro, revision: 4) == [12, 4])
    let decoded3 = NoiseCycleCodec.decode(echo: [12, 4], model: buds3Pro)
    #expect(decoded3?.left == [.anc, .off])
    #expect(decoded3?.right == [.ambient, .off])
    // Status byte uses the canonical mask. 0x99 is the live Buds3 Pro capture
    // (R630XXU0AZG2): ANC + Ambient on both sides.
    let status3 = NoiseCycleCodec.decode(statusByte: 0x99, model: buds3Pro, revision: 4)
    #expect(status3.left == [.anc, .ambient])
    #expect(status3.right == [.anc, .ambient])
    let status3Mixed = NoiseCycleCodec.decode(statusByte: 0xC5, model: buds3Pro, revision: 4)
    #expect(status3Mixed.left == [.anc, .off])
    #expect(status3Mixed.right == [.ambient, .off])

    // Buds Pro rev 8: three booleans per side, left first.
    #expect(NoiseCycleCodec.encode(left: [.anc, .off], right: [.ambient, .off], model: budsPro, revision: 8)
        == [1, 0, 1, 0, 1, 1])
    let statusPro = NoiseCycleCodec.decode(statusByte: 0x53, model: budsPro, revision: 8)
    #expect(statusPro.left == [.anc, .off])
    #expect(statusPro.right == [.ambient, .off])

    // Buds2 rev 4: single-side, only the first three bytes are sent.
    #expect(NoiseCycleCodec.encode(left: [.anc, .off], right: [.ambient, .off], model: buds2, revision: 4) == [1, 0, 1])
    let status2 = NoiseCycleCodec.decode(statusByte: 0x05, model: buds2, revision: 4)
    #expect(status2.left == [.anc, .off])
    #expect(status2.right == [.anc, .off])
}
