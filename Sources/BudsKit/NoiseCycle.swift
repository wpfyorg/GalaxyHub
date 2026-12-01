import Foundation

/// Modes that touch-and-hold can cycle through. The raw values are the
/// canonical (Buds4-style) bit layout used inside this app: Ambient=1,
/// Adaptive=2, Off=4, ANC=8. Older models use other wire layouts; see
/// `NoiseCycleCodec`, which converts between this set and each model's bytes.
public struct NoiseCycleModes: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let ambient = NoiseCycleModes(rawValue: 0x01)
    public static let adaptive = NoiseCycleModes(rawValue: 0x02)
    public static let off = NoiseCycleModes(rawValue: 0x04)
    public static let anc = NoiseCycleModes(rawValue: 0x08)

    public static let displayOrder: [NoiseCycleModes] = [.anc, .ambient, .adaptive, .off]

    public var count: Int { rawValue.nonzeroBitCount }

    public var title: String {
        switch self {
        case .ambient: return "Ambient"
        case .adaptive: return "Adaptive"
        case .off: return "Off"
        case .anc: return "Noise cancelling"
        default:
            return Self.displayOrder.filter { contains($0) }.map(\.title).joined(separator: " + ")
        }
    }
}

public struct NoiseCycleCapability: Equatable, Sendable {
    /// Modes the earbuds can include in the cycle.
    public var modes: [NoiseCycleModes]
    /// True when the firmware only accepts exactly two modes (Buds3 and earlier).
    public var pairOnly: Bool
    /// True when left and right earbud can be configured independently.
    public var perSide: Bool

    /// Valid selections for pair-only models.
    public var pairs: [NoiseCycleModes] {
        var result: [NoiseCycleModes] = []
        for (i, a) in modes.enumerated() {
            for b in modes[(i + 1)...] { result.append(a.union(b)) }
        }
        return result
    }

    public func isValid(_ set: NoiseCycleModes) -> Bool {
        let all = modes.reduce(NoiseCycleModes()) { $0.union($1) }
        guard all.isSuperset(of: set) else { return false }
        return pairOnly ? set.count == 2 : set.count >= 2
    }
}

/// Wire encoding of the touch-and-hold noise control cycle (message 0x93).
///
/// Sources (GalaxyBudsClient `TouchAndHoldNoiseControls` encoder and
/// `ExtendedStatusUpdateDecoder`):
///  - Buds4 and newer: one canonical bitmask byte per side, `[left, right]`.
///  - Buds3 family: one byte per side, `[left, right]`, with ANC=8, Off=4 and
///    ambient implied: 12 = ANC+Off, 4 = Ambient+Off, 8 = ANC+Ambient.
///  - Earlier dual-side models: three booleans `[anc, ambient, off]` per side,
///    left side first. Single-side firmware gets only the first three bytes.
///
/// Status byte 21 holds the current state: right side in the low nibble, left
/// in the high nibble. For Buds3 and newer the nibbles use the canonical mask
/// (Ambient=1, Adaptive=2, Off=4, ANC=8). This is confirmed by a live Buds3 Pro
/// capture where the byte is `0x99` (ANC + Ambient on both sides), which the
/// write table below cannot express. The write table (12/4/8) only applies to
/// the 0x93 request and its ACK echo.
public enum NoiseCycleCodec {
    private static func isBuds4Family(_ model: DeviceModel) -> Bool { model.id == .buds4 || model.id == .buds4Pro }
    private static func isBuds3Family(_ model: DeviceModel) -> Bool {
        model.id == .buds3 || model.id == .buds3Pro || model.id == .buds3Fe
    }

    /// Whether a pre-Buds3 firmware revision reports separate left/right cycles.
    private static func isDualSide(_ model: DeviceModel, revision: Int) -> Bool {
        switch model.id {
        case .budsPro: return revision >= 8
        case .buds2: return revision >= 5
        case .buds, .budsPlus, .budsLive: return false
        default: return true
        }
    }

    /// `nil` when the app cannot write a cycle for this model (hidden in UI).
    public static func capability(for model: DeviceModel, revision: Int) -> NoiseCycleCapability? {
        guard model.supports(.noiseControlCycle), model.supports(.noiseControl) else { return nil }
        var modes: [NoiseCycleModes] = [.anc, .ambient]
        if model.supports(.adaptiveMode) { modes.append(.adaptive) }
        modes.append(.off)
        return NoiseCycleCapability(modes: modes,
                                    pairOnly: !isBuds4Family(model),
                                    perSide: isBuds4Family(model) || isBuds3Family(model)
                                        || isDualSide(model, revision: revision))
    }

    /// Converts the raw status byte to canonical per-side sets.
    public static func decode(statusByte raw: UInt8, model: DeviceModel, revision: Int)
        -> (left: NoiseCycleModes, right: NoiseCycleModes) {
        let low = raw & 0x0F
        let high = raw >> 4
        if isBuds4Family(model) || isBuds3Family(model) {
            return (NoiseCycleModes(rawValue: high), NoiseCycleModes(rawValue: low))
        }
        let right = decodeNibble(low, buds3Family: false)
        if !isDualSide(model, revision: revision) { return (right, right) }
        return (decodeNibble(high, buds3Family: false), right)
    }

    private static func decodeNibble(_ n: UInt8, buds3Family: Bool) -> NoiseCycleModes {
        if buds3Family {
            switch n {
            case 12: return [.anc, .off]
            case 4: return [.ambient, .off]
            case 8: return [.anc, .ambient]
            default: break
            }
        }
        // Earlier layout: Off=1, Ambient=2, ANC=4.
        var set = NoiseCycleModes()
        if n & 0x01 != 0 { set.insert(.off) }
        if n & 0x02 != 0 { set.insert(.ambient) }
        if n & 0x04 != 0 { set.insert(.anc) }
        return set
    }

    /// Decodes the 2-byte request echoed back in an ACK (Buds3 and newer).
    public static func decode(echo payload: [UInt8], model: DeviceModel)
        -> (left: NoiseCycleModes, right: NoiseCycleModes)? {
        guard payload.count >= 2 else { return nil }
        if isBuds4Family(model) {
            return (NoiseCycleModes(rawValue: payload[0] & 0x0F), NoiseCycleModes(rawValue: payload[1] & 0x0F))
        }
        if isBuds3Family(model) {
            return (decodeNibble(payload[0], buds3Family: true), decodeNibble(payload[1], buds3Family: true))
        }
        return nil
    }

    /// Builds the 0x93 payload, or `nil` when the selection is not writable.
    public static func encode(left: NoiseCycleModes, right: NoiseCycleModes,
                              model: DeviceModel, revision: Int) -> [UInt8]? {
        guard let cap = capability(for: model, revision: revision),
              cap.isValid(left), cap.isValid(right) else { return nil }
        if isBuds4Family(model) { return [left.rawValue, right.rawValue] }
        if isBuds3Family(model) {
            guard let l = buds3Byte(left), let r = buds3Byte(right) else { return nil }
            return [l, r]
        }
        guard let l = legacyBytes(left), let r = legacyBytes(right) else { return nil }
        return isDualSide(model, revision: revision) ? l + r : l
    }

    private static func buds3Byte(_ set: NoiseCycleModes) -> UInt8? {
        switch set {
        case [.anc, .off]: return 12
        case [.ambient, .off]: return 4
        case [.anc, .ambient]: return 8
        default: return nil
        }
    }

    private static func legacyBytes(_ set: NoiseCycleModes) -> [UInt8]? {
        switch set {
        case [.anc, .off]: return [1, 0, 1]
        case [.ambient, .off]: return [0, 1, 1]
        case [.anc, .ambient]: return [1, 1, 0]
        default: return nil
        }
    }
}
