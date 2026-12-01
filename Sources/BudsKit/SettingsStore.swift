import Foundation

public struct SavedDeviceSettings: Codable, Equatable {
    public var modelOverride: String?
    public var detectedModel: String?
    public var noiseMode: Int?
    public var ancLevelHigh: Bool?
    public var ambientVolume: Int?
    public var eqEnabled: Bool?
    public var eqPreset: Int?
    public var customEQBands: [Int]?
    public var touchpadLocked: Bool?
    public var touchSingle: Bool?
    public var touchDouble: Bool?
    public var touchTriple: Bool?
    public var touchHold: Bool?
    public var touchSwipe: Bool?
    public var touchDoubleDuringCall: Bool?
    public var touchHoldDuringCall: Bool?
    public var doubleTapVolume: Bool?
    public var detectConversations: Bool?
    public var adaptiveVolume: Bool?
    public var sirenDetect: Bool?
    public var autoPause: Bool?
    public var sidetone: Bool?
    public var extraHighAmbient: Bool?
    public var ambientCustomEnabled: Bool?
    public var ambientCustomLeft: Int?
    public var ambientCustomRight: Int?
    public var ambientTone: Int?
    public var seamlessConnection: Bool?
    public var ancWithOneEarbud: Bool?
    public var detectConversationsDuration: Int?
    public var speakSeamlessly: Bool?
    public var spatialAudio: Bool?
    public var headTracking: Bool?
    public var touchLeftAction: Int?
    public var touchRightAction: Int?
    public var cycleLeft: UInt8?
    public var cycleRight: UInt8?

    public init() {}
}

public final class SettingsStore {
    public static let shared = SettingsStore()
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Keys {
        static let lastAddress = "lastAddress"
        static let autoReconnect = "autoReconnect"
        static let rememberSettings = "rememberSettings"
        static let menuBarBattery = "menuBarBattery"
        static let autoClaimAudio = "autoClaimAudio"
        static let deviceStates = "deviceStates"
        static let hotkeysEnabled = "hotkeysEnabled"
    }

    public var lastAddress: String? {
        get { defaults.string(forKey: Keys.lastAddress) }
        set { defaults.set(newValue, forKey: Keys.lastAddress) }
    }

    public var autoReconnect: Bool {
        get { defaults.object(forKey: Keys.autoReconnect) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.autoReconnect) }
    }

    public var rememberSettings: Bool {
        get { defaults.object(forKey: Keys.rememberSettings) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Keys.rememberSettings) }
    }

    public var menuBarBattery: Bool {
        get { defaults.object(forKey: Keys.menuBarBattery) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.menuBarBattery) }
    }

    public var autoClaimAudio: Bool {
        get { defaults.object(forKey: Keys.autoClaimAudio) as? Bool ?? false }
        set { defaults.set(newValue, forKey: Keys.autoClaimAudio) }
    }

    /// Shared with the app's `@AppStorage("hotkeysEnabled")` toggle.
    public var hotkeysEnabled: Bool {
        get { defaults.object(forKey: Keys.hotkeysEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Keys.hotkeysEnabled) }
    }

    private var allStates: [String: SavedDeviceSettings] {
        get {
            guard let data = defaults.data(forKey: Keys.deviceStates),
                  let decoded = try? JSONDecoder().decode([String: SavedDeviceSettings].self, from: data) else { return [:] }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.deviceStates)
            }
        }
    }

    public func state(for address: String) -> SavedDeviceSettings {
        allStates[normalize(address)] ?? SavedDeviceSettings()
    }

    public func update(for address: String, _ mutate: (inout SavedDeviceSettings) -> Void) {
        var states = allStates
        var state = states[normalize(address)] ?? SavedDeviceSettings()
        mutate(&state)
        states[normalize(address)] = state
        allStates = states
    }

    public func forget(address: String) {
        var states = allStates
        states.removeValue(forKey: normalize(address))
        allStates = states
        if normalize(lastAddress ?? "") == normalize(address) {
            lastAddress = nil
        }
    }

    private func normalize(_ address: String) -> String {
        address.lowercased().replacingOccurrences(of: ":", with: "-")
    }
}
