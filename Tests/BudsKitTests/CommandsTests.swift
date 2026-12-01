import Foundation
import Testing
@testable import BudsKit

private func le64(_ b: ArraySlice<UInt8>) -> Int64 {
    var v: UInt64 = 0
    for (i, byte) in b.enumerated() { v |= UInt64(byte) << (8 * UInt64(i)) }
    return Int64(bitPattern: v)
}

private func le32(_ b: ArraySlice<UInt8>) -> Int32 {
    var v: UInt32 = 0
    for (i, byte) in b.enumerated() { v |= UInt32(byte) << (8 * UInt32(i)) }
    return Int32(bitPattern: v)
}

@Suite struct CommandsEncodingTests {
    // MARK: - Empty-payload queries

    @Test func emptyPayloadQueries() {
        let cases: [(SPPFrame, UInt8)] = [
            (Commands.debugSKU(), MsgID.debugSKU),
            (Commands.debugSerial(), MsgID.debugSerialNumber),
            (Commands.versionInfo(), MsgID.versionInfo),
            (Commands.cradleSerial(), MsgID.cradleSerialNumber),
            (Commands.multipoint(), MsgID.multipointInfo),
            (Commands.customEQQuery(), MsgID.customEqualizerRecv),
            (Commands.batteryType(), MsgID.batteryType)
        ]
        for (frame, id) in cases {
            #expect(frame.id == id)
            #expect(frame.payload.isEmpty)
            #expect(frame.direction == .request)
        }
    }

    @Test func managerInfo() {
        let f = Commands.managerInfo()
        #expect(f.id == 0x88)
        #expect(f.payload == [1, 1, 34])
    }

    @Test func updateTimeLayout() {
        let before = Int64(Date().timeIntervalSince1970 * 1000)
        let f = Commands.updateTime()
        let after = Int64(Date().timeIntervalSince1970 * 1000)
        #expect(f.id == 0xA7)
        #expect(f.payload.count == 12)
        let ts = le64(f.payload[0..<8])
        #expect(ts >= before && ts <= after)
        #expect(le32(f.payload[8..<12]) == Int32(TimeZone.current.secondsFromGMT() * 1000))
    }

    // MARK: - Noise control

    @Test func noiseModeBytes() {
        for mode in NoiseMode.allCases {
            let f = Commands.noiseMode(mode)
            #expect(f.id == 0x78)
            #expect(f.payload == [UInt8(mode.rawValue)])
        }
        #expect(Commands.noiseMode(.adaptive).payload == [3])
    }

    @Test func legacyAmbientAndANC() {
        #expect(Commands.legacyAmbient(true).id == 0x80)
        #expect(Commands.legacyAmbient(true).payload == [1])
        #expect(Commands.legacyAmbient(false).payload == [0])
        #expect(Commands.legacyANC(true).id == 0x98)
        #expect(Commands.legacyANC(true).payload == [1])
        #expect(Commands.legacyANC(false).payload == [0])
    }

    @Test func ancLevel() {
        #expect(Commands.ancLevel(true).id == 0x83)
        #expect(Commands.ancLevel(true).payload == [1])
        #expect(Commands.ancLevel(false).payload == [0])
    }

    @Test func ambientVolumeClamps() {
        #expect(Commands.ambientVolume(2).id == 0x84)
        #expect(Commands.ambientVolume(2).payload == [2])
        #expect(Commands.ambientVolume(-5).payload == [0])
        #expect(Commands.ambientVolume(300).payload == [255])
    }

    @Test func customAmbient() {
        let f = Commands.customAmbient(enabled: true, left: 3, right: 5, tone: 2)
        #expect(f.id == 0x82)
        #expect(f.payload == [1, 3, 5, 2])
        #expect(Commands.customAmbient(enabled: false, left: 0, right: 0, tone: 0).payload == [0, 0, 0, 0])
        #expect(Commands.customAmbient(enabled: true, left: -1, right: 999, tone: -9).payload == [1, 0, 255, 0])
    }

    // MARK: - Simple toggles

    @Test func booleanToggles() {
        let toggles: [(Bool) -> SPPFrame] = [
            Commands.sidetone, Commands.extraHighAmbient, Commands.doubleTapVolume,
            Commands.detectConversations, Commands.ancWithOneEarbud, Commands.adaptiveVolume,
            Commands.sirenDetect, Commands.autoPause, Commands.speakSeamlessly,
            Commands.spatialAudio
        ]
        let ids: [UInt8] = [0x8B, 0x96, 0x95, 0x7A, 0x6F, 0xD9, 0xDE, 0x6C, 0x7D, 0x7C]
        for (make, id) in zip(toggles, ids) {
            #expect(make(true).id == id)
            #expect(make(true).payload == [1])
            #expect(make(false).payload == [0])
        }
    }

    @Test func detectConversationsDurationClamps() {
        #expect(Commands.detectConversationsDuration(0).id == 0x7B)
        #expect(Commands.detectConversationsDuration(0).payload == [0])
        #expect(Commands.detectConversationsDuration(1).payload == [1])
        #expect(Commands.detectConversationsDuration(2).payload == [2])
        #expect(Commands.detectConversationsDuration(3).payload == [2])
        #expect(Commands.detectConversationsDuration(-4).payload == [0])
    }

    @Test func seamlessConnectionIsInverted() {
        #expect(Commands.seamlessConnection(true).id == 0xAF)
        #expect(Commands.seamlessConnection(true).payload == [0])
        #expect(Commands.seamlessConnection(false).payload == [1])
    }

    // MARK: - Equalizer

    @Test func equalizerModern() {
        #expect(Commands.equalizer(enabled: true, preset: 0).id == 0x86)
        #expect(Commands.equalizer(enabled: true, preset: 0).payload == [1])
        #expect(Commands.equalizer(enabled: true, preset: 4).payload == [5])
        #expect(Commands.equalizer(enabled: false, preset: 4).payload == [0])
        #expect(Commands.equalizer(enabled: true, preset: -3).payload == [0])
    }

    @Test func legacyEqualizerAddsFiveOffset() {
        let f = Commands.legacyEqualizer(enabled: true, preset: 0)
        #expect(f.id == 0x86)
        #expect(f.payload == [1, 5])
        #expect(Commands.legacyEqualizer(enabled: true, preset: 3).payload == [1, 8])
        #expect(Commands.legacyEqualizer(enabled: false, preset: 2).payload == [0, 7])
        #expect(Commands.legacyEqualizer(enabled: true, preset: -9).payload == [1, 0])
    }

    @Test func customEqualizerBitPatterns() {
        let f = Commands.customEqualizer(bands: [-10, -1, 0, 1, 10, 5, -5, 2, -2])
        #expect(f.id == 0x89)
        #expect(f.payload == [9, 0xF6, 0xFF, 0x00, 0x01, 0x0A, 0x05, 0xFB, 0x02, 0xFE])
    }

    @Test func customEqualizerClampsRangeAndCount() {
        let f = Commands.customEqualizer(bands: [-99, 99, 11, -11, 0, 0, 0, 0, 0, 7, 7])
        #expect(f.payload.first == 9) // extra bands dropped
        #expect(Array(f.payload.dropFirst().prefix(4)) == [0xF6, 0x0A, 0x0A, 0xF6])
        #expect(f.payload.count == 10)
        #expect(Commands.customEqualizer(bands: [1, 2]).payload == [2, 1, 2])
        #expect(Commands.customEqualizer(bands: []).payload == [0])
    }

    // MARK: - Find, touch, fit

    @Test func findMyEarbuds() {
        #expect(Commands.findMyEarbuds(active: true).id == 0xA0)
        #expect(Commands.findMyEarbuds(active: false).id == 0xA1)
        #expect(Commands.findMyEarbuds(active: true).payload.isEmpty)
        #expect(Commands.findMyEarbudsWhileWearing(active: true).id == 0xA6)
        #expect(Commands.findMyEarbudsWhileWearing(active: false).id == 0xA1)
        #expect(Commands.findMyEarbudsWhileWearing(active: true).payload.isEmpty)
    }

    @Test func touchCommands() {
        let o = Commands.touchOptions(left: 0x12, right: 0x34)
        #expect(o.id == 0x92)
        #expect(o.payload == [0x12, 0x34])
        #expect(Commands.lockTouchpad(locked: true).id == 0x90)
        #expect(Commands.lockTouchpad(locked: true).payload == [1])
        #expect(Commands.lockTouchpad(locked: false).payload == [0])
        let c = Commands.noiseControlCycle(bitsLeft: 0x07, bitsRight: 0x05)
        #expect(c.id == 0x93)
        #expect(c.payload == [7, 5])
    }

    @Test func spatialAndHeadTracking() {
        #expect(Commands.spatialAudio(true).id == 0x7C)
        #expect(Commands.headTracking(true).id == 0x7C)
        #expect(Commands.headTracking(true).payload == [1, 1])
        #expect(Commands.headTracking(false).payload == [1, 0])
    }

    @Test func fitTest() {
        #expect(Commands.fitTest(true).id == 0x9D)
        #expect(Commands.fitTest(true).payload == [1])
        #expect(Commands.fitTest(false).payload == [0])
    }

    @Test func rawPassesThrough() {
        let f = Commands.raw(id: 0xEE, payload: [9, 8, 7])
        #expect(f.id == 0xEE)
        #expect(f.payload == [9, 8, 7])
    }

    // MARK: - Golden full frames

    @Test func goldenModernFrames() throws {
        let f = Commands.noiseMode(.ambient)
        let enc = try #require(SPPCodec.encode(id: f.id, payload: f.payload, style: .modern))
        #expect(enc.hexString == "fd 04 00 78 02 b2 a1 dd")

        let m = Commands.managerInfo()
        let menc = try #require(SPPCodec.encode(id: m.id, payload: m.payload, style: .modern))
        #expect(menc.hexString == "fd 06 00 88 01 01 22 da 58 dd")
    }

    @Test func goldenLegacyFrameStructure() throws {
        let f = Commands.legacyAmbient(true)
        let enc = try #require(SPPCodec.encode(id: f.id, payload: f.payload, style: .legacy))
        // FE <type=0 request> <size=id+payload+crc=4> <id> <payload> <crc16> EE
        #expect(enc.count == 8)
        #expect(Array(enc[0..<5]) == [0xFE, 0x00, 0x04, 0x80, 0x01])
        #expect(Array(enc[5..<7]) == CRC16.wireBytes([0x80, 0x01]))
        #expect(enc.last == 0xEE)
    }

    @Test func commandFramesRoundTripInBothStyles() throws {
        let frames = [Commands.legacyEqualizer(enabled: true, preset: 2),
                      Commands.customEqualizer(bands: [-10, 0, 10, 1, 2, 3, 4, 5, 6]),
                      Commands.touchOptions(left: 1, right: 2)]
        for style in [FrameStyle.legacy, .modern] {
            for f in frames {
                let enc = try #require(SPPCodec.encode(id: f.id, payload: f.payload, style: style))
                let dec = try #require(SPPCodec.decodeSingle(enc, style: style))
                #expect(dec.id == f.id)
                #expect(dec.payload == f.payload)
                #expect(dec.direction == .request)
            }
        }
    }
}

@Suite struct PayloadParserTests {
    private func ascii(_ s: String, pad: Int) -> [UInt8] {
        Array(s.utf8) + [UInt8](repeating: 0, count: pad - s.utf8.count)
    }

    @Test func skuBothSides() {
        let p = ascii("SM-R630NZKAEUE", pad: 14) + ascii("SM-R630NZWAEUE", pad: 14)
        let r = PayloadParser.parseSKU(p)
        #expect(r.left == "SM-R630NZKAEUE")
        #expect(r.right == "SM-R630NZWAEUE")
    }

    @Test func skuLeftOnlyAndShort() {
        let r = PayloadParser.parseSKU(ascii("SM-R177NZKA", pad: 14))
        #expect(r.left == "SM-R177NZKA")
        #expect(r.right == nil)
        let s = PayloadParser.parseSKU([UInt8](repeating: 0x41, count: 13))
        #expect(s.left == nil && s.right == nil)
    }

    @Test func skuEmptyRightIsNil() {
        let p = ascii("SM-R190", pad: 14) + [UInt8](repeating: 0, count: 14)
        let r = PayloadParser.parseSKU(p)
        #expect(r.left == "SM-R190")
        #expect(r.right == nil)
    }

    @Test func skuAllZeroLeftIsNil() {
        #expect(PayloadParser.parseSKU([UInt8](repeating: 0, count: 28)).left == nil)
    }

    @Test func versionInfoSkipsTwoBytes() {
        let p: [UInt8] = [0x01, 0x02] + ascii("R630XXU0AXA1", pad: 14) + ascii("R630XXU0AXA2", pad: 14)
        let r = PayloadParser.parseVersionInfo(p)
        #expect(r.left == "R630XXU0AXA1")
        #expect(r.right == "R630XXU0AXA2")
    }

    @Test func versionInfoLeftOnlyAndShort() {
        let p: [UInt8] = [0, 0] + ascii("R175XX", pad: 14)
        let r = PayloadParser.parseVersionInfo(p)
        #expect(r.left == "R175XX")
        #expect(r.right == nil)
        let s = PayloadParser.parseVersionInfo([UInt8](repeating: 0x41, count: 15))
        #expect(s.left == nil && s.right == nil)
    }

    @Test func buildInfo() {
        #expect(PayloadParser.parseBuildInfo(Array("  R630 build \n".utf8)) == "R630 build")
        #expect(PayloadParser.parseBuildInfo([]) == nil)
        #expect(PayloadParser.parseBuildInfo([0, 0x41]) == nil) // stops at first NUL
    }

    @Test func customEQOffsetMath() {
        // preset 1: offset = 2 + 0 * 9 = 2
        let one = PayloadParser.parseCustomEQ([1, 9] + [0xF6, 0xFF, 0, 1, 10, 5, 0xFB, 2, 0xFE])
        #expect(one?.presetCount == 1)
        #expect(one?.bandCount == 9)
        #expect(one?.bands == [-10, -1, 0, 1, 10, 5, -5, 2, -2])
        // preset 3: offset = 2 + 2 * 3 = 8; earlier presets skipped
        let p: [UInt8] = [3, 3, 9, 9, 9, 8, 8, 8, 0xFE, 0, 2]
        let three = PayloadParser.parseCustomEQ(p)
        #expect(three?.presetCount == 3)
        #expect(three?.bands == [-2, 0, 2])
    }

    @Test func customEQPresetZeroUsesBaseOffset() {
        let r = PayloadParser.parseCustomEQ([0, 2, 5, 6])
        #expect(r?.bands == [5, 6])
    }

    @Test func customEQRejectsBadInput() {
        #expect(PayloadParser.parseCustomEQ([]) == nil)
        #expect(PayloadParser.parseCustomEQ([1]) == nil)
        #expect(PayloadParser.parseCustomEQ([1, 0]) == nil)
        #expect(PayloadParser.parseCustomEQ([2, 3, 1, 2, 3]) == nil) // needs 5 + 3 bytes
        #expect(PayloadParser.parseCustomEQ([1, 9, 1, 2]) == nil)
    }

    @Test func multipoint() {
        let m = PayloadParser.parseMultipoint([2, 1, 0, 0, 0x03])
        #expect(m?.revision == 2)
        #expect(m?.supported == true)
        #expect(m?.haveDevices == true)
        #expect(m?.audioFocusForeground == true)
        #expect(m?.streamingMask == 3)
        let n = PayloadParser.parseMultipoint([0, 0, 1, 1, 0])
        #expect(n?.supported == false)
        #expect(n?.haveDevices == false)
        #expect(n?.audioFocusForeground == false)
        #expect(PayloadParser.parseMultipoint([1, 1, 0, 0]) == nil)
    }

    @Test func acknowledgement() {
        let a = PayloadParser.parseAcknowledgement([0x78, 1, 2])
        #expect(a?.command == 0x78)
        #expect(a?.payload == [1, 2])
        #expect(PayloadParser.parseAcknowledgement([0x42])?.payload == [])
        #expect(PayloadParser.parseAcknowledgement([]) == nil)
    }

    @Test func fitResult() {
        let r = PayloadParser.parseFitResult([2, 1])
        #expect(r?.left == 2)
        #expect(r?.right == 1)
        #expect(PayloadParser.parseFitResult([1]) == nil)
    }

    @Test func batteryType() {
        #expect(PayloadParser.parseBatteryType([0]) == "Unknown")
        #expect(PayloadParser.parseBatteryType([1]) == "AA")
        #expect(PayloadParser.parseBatteryType([2]) == "AAA")
        #expect(PayloadParser.parseBatteryType([3]) == "Coin")
        #expect(PayloadParser.parseBatteryType([9]) == "Type 9")
        #expect(PayloadParser.parseBatteryType([]) == nil)
    }

    @Test func chargingStatusBits() {
        func c(_ b: UInt8) -> [Bool] {
            let r = PayloadParser.parseChargingStatus(b)
            return [r.left, r.right, r.cradle]
        }
        #expect(c(0x00) == [false, false, false])
        #expect(c(0x10) == [true, false, false])
        #expect(c(0x04) == [false, true, false])
        #expect(c(0x01) == [false, false, true])
        #expect(c(0x15) == [true, true, true])
        #expect(c(0xEA) == [false, false, false]) // unrelated bits ignored
    }
}

// MARK: - Removable section: gameMode and callPathControl
// Delete everything below this line if either command is removed from Commands.

@Suite struct RemovableCommandsTests {
    @Test func gameMode() {
        #expect(Commands.gameMode(true).id == 0x87)
        #expect(Commands.gameMode(true).payload == [1])
        #expect(Commands.gameMode(false).payload == [0])
    }

    @Test func callPathControlIsInverted() {
        #expect(Commands.callPathControl(true).id == 0x6E)
        #expect(Commands.callPathControl(true).payload == [0])
        #expect(Commands.callPathControl(false).payload == [1])
    }
}
