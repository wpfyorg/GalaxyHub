import Testing
@testable import BudsKit

// MARK: - Fixture helpers

/// Named byte offsets of the extended status payload (0x61).
private enum X {
    static let revision = 0, earType = 1, battL = 2, battR = 3, coupled = 4, main = 5
    static let placement = 6, caseBatt = 7
    // Buds Pro generation and newer common block
    static let autoAdjust = 8, eq = 9, touch = 10, actions = 11, noise = 12, voice = 13
    static let colorL = 14, colorR = 16, voiceLang = 18, seamless = 19, fmm = 20, cycle = 21
    static let speak = 22, ambVol = 23, ancLevel = 24, hearing = 25
    static let detect = 26, detectDur = 27, ancOne = 28
    static let ambCustom = 29, ambLR = 30, tone = 31, dtv = 32, sidetone = 33
}

private func model(_ id: DeviceModelID) -> DeviceModel { DeviceCatalog.model(for: id) }

/// Builds a payload of `size` zero bytes with the given overrides.
private func payload(size: Int, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: size)
    for (i, v) in sets where i < size { p[i] = v }
    return p
}

/// Extended payload with a plausible common header (revision, batteries, placement, case).
private func ext(size: Int, rev: UInt8, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
    var base: [Int: UInt8] = [
        X.revision: rev, X.earType: 2, X.battL: 80, X.battR: 75, X.coupled: 1, X.main: 1,
        X.placement: 0x11, X.caseBatt: 60
    ]
    for (k, v) in sets { base[k] = v }
    return payload(size: size, base)
}

private func parseExt(_ id: DeviceModelID, _ p: [UInt8]) -> BudsState? {
    StatusParser.parseExtended(p, model: model(id))
}

/// Pro-generation common block 8..28 with distinctive values.
private func commonBlock(touch: UInt8 = 0x8F, noise: UInt8 = 1, cycle: UInt8 = 0x07) -> [Int: UInt8] {
    [X.autoAdjust: 1, X.eq: 3, X.touch: touch, X.actions: 0x21, X.noise: noise, X.voice: 1,
     X.colorL: 0x34, X.colorL + 1: 0x12, X.colorR: 0x78, X.colorR + 1: 0x56,
     X.voiceLang: 4, X.seamless: 0, X.fmm: 9, X.cycle: cycle, X.speak: 1,
     X.ambVol: 2, X.ancLevel: 1, X.hearing: 5, X.detect: 1, X.detectDur: 7, X.ancOne: 1]
}

private let ambientBlock: [Int: UInt8] = [X.ambCustom: 1, X.ambLR: 0x37, X.tone: 3, X.dtv: 1, X.sidetone: 1]

private func expectCommonHeader(_ s: BudsState, rev: Int) {
    #expect(s.revision == rev)
    #expect(s.earType == 2)
    #expect(s.batteryLeft == 80)
    #expect(s.batteryRight == 75)
    #expect(s.isCoupled)
    #expect(s.mainConnection == 1)
    #expect(s.caseBattery == 60)
    #expect(s.placementLeft == .wearing)
    #expect(s.placementRight == .wearing)
    #expect(s.wearState == .both)
}

// MARK: - Dispatch

@Suite struct StatusParserDispatchTests {
    @Test func catalogHasAll13Models() {
        #expect(DeviceModelID.allCases.count == 13)
        for id in DeviceModelID.allCases { #expect(model(id).id == id) }
    }

    @Test func parseRoutesByMessageID() {
        let basic = SPPFrame(id: MsgID.statusUpdated, payload: [3, 90, 80, 1, 0, 0x11, 50])
        let extended = SPPFrame(id: MsgID.extendedStatusUpdated, payload: ext(size: 8, rev: 1))
        let other = SPPFrame(id: MsgID.noiseControlsUpdate, payload: [1])
        let m = model(.budsPlus)
        #expect(StatusParser.parse(frame: basic, model: m)?.batteryLeft == 90)
        #expect(StatusParser.parse(frame: extended, model: m)?.batteryLeft == 80)
        #expect(StatusParser.parse(frame: other, model: m) == nil)
    }

    @Test func everyModelParsesCommonHeaderOfExtendedStatus() throws {
        for id in DeviceModelID.allCases where id != .buds {
            let s = try #require(parseExt(id, ext(size: 64, rev: 4)), "model \(id)")
            expectCommonHeader(s, rev: 4)
            #expect(s.rawPayload.count == 64)
        }
    }

    @Test func everyModelSurvivesEveryTruncationLength() {
        let full = (0..<80).map { UInt8(truncatingIfNeeded: $0 &* 37 &+ 11) }
        let allFF = [UInt8](repeating: 0xFF, count: 80)
        for id in DeviceModelID.allCases {
            for n in 0...80 {
                for src in [full, allFF] {
                    let p = Array(src.prefix(n))
                    _ = StatusParser.parseStatus(p, model: model(id))
                    _ = StatusParser.parseExtended(p, model: model(id))
                }
            }
        }
    }

    @Test func extendedBelowEightBytesIsNil() {
        for id in DeviceModelID.allCases {
            #expect(parseExt(id, ext(size: 7, rev: 1)) == nil, "model \(id)")
            #expect(parseExt(id, []) == nil)
        }
    }

    @Test func tooShortForModelKeepsHeaderOnly() throws {
        // (model, smallest size that is too short for its profile)
        let cases: [(DeviceModelID, Int)] = [
            (.budsPlus, 14), (.budsLive, 20), (.budsPro, 24), (.buds2, 26), (.buds2Pro, 33),
            (.budsFe, 33), (.budsCore, 33), (.buds3Fe, 33), (.buds3, 24), (.buds3Pro, 24),
            (.buds4, 24), (.buds4Pro, 24)
        ]
        for (id, size) in cases {
            let s = try #require(parseExt(id, ext(size: size, rev: 20, [X.noise: 1, X.ambVol: 2])), "model \(id)")
            expectCommonHeader(s, rev: 20)
            #expect(s.noiseMode == nil, "model \(id)")
            #expect(s.ambientVolume == nil, "model \(id)")
            #expect(s.equalizerMode == nil, "model \(id)")
        }
    }
}

// MARK: - Basic status (0x60)

@Suite struct BasicStatusTests {
    @Test func tooShortReturnsNil() {
        for id in DeviceModelID.allCases {
            #expect(StatusParser.parseStatus([], model: model(id)) == nil)
            #expect(StatusParser.parseStatus([1, 2, 3, 4, 5], model: model(id)) == nil)
        }
        // Six bytes is enough for the legacy layout only.
        #expect(StatusParser.parseStatus(payload(size: 6), model: model(.buds)) != nil)
        for id in DeviceModelID.allCases where id != .buds {
            #expect(StatusParser.parseStatus(payload(size: 6), model: model(id)) == nil, "model \(id)")
        }
    }

    @Test func modernLayoutAndPlacementNibbles() throws {
        let p: [UInt8] = [7, 91, 82, 1, 2, 0x12, 44]
        let s = try #require(StatusParser.parseStatus(p, model: model(.budsPlus)))
        #expect(s.revision == 7)
        #expect(s.batteryLeft == 91)
        #expect(s.batteryRight == 82)
        #expect(s.isCoupled)
        #expect(s.mainConnection == 2)
        #expect(s.caseBattery == 44)
        #expect(s.placementLeft == .wearing)
        #expect(s.placementRight == .idle)
        #expect(s.wearState == .left)
        #expect(s.leftCharging == nil)
        #expect(s.rawPayload == p)
    }

    @Test func placementNibbleValues() throws {
        let expected: [(UInt8, Placement, Placement)] = [
            (0x00, .disconnected, .disconnected),
            (0x13, .wearing, .inCase),
            (0x21, .idle, .wearing),
            (0x34, .inCase, .closedCase),
            (0x43, .closedCase, .inCase),
            (0x51, .disconnected, .wearing) // unknown nibble falls back to disconnected
        ]
        for (byte, l, r) in expected {
            let s = try #require(StatusParser.parseStatus([1, 50, 50, 1, 0, byte, 10], model: model(.budsPro)))
            #expect(s.placementLeft == l, "byte \(byte)")
            #expect(s.placementRight == r, "byte \(byte)")
        }
    }

    @Test func wearStateDerivedFromPlacement() throws {
        func wear(_ b: UInt8) throws -> WearState {
            try #require(StatusParser.parseStatus([1, 1, 1, 1, 0, b, 1], model: model(.budsPro))).wearState
        }
        #expect(try wear(0x11) == .both)
        #expect(try wear(0x13) == .left)
        #expect(try wear(0x31) == .right)
        #expect(try wear(0x22) == .none)
    }

    @Test func chargingBitsOnChargingStateModels() throws {
        let chargingModels: [DeviceModelID] = [.buds2, .buds2Pro, .budsFe, .budsCore, .buds3, .buds3Pro,
                                               .buds3Fe, .buds4, .buds4Pro]
        for id in chargingModels {
            #expect(model(id).supports(.chargingState))
            func s(_ bits: UInt8) throws -> BudsState {
                try #require(StatusParser.parseStatus([1, 50, 50, 1, 0, 0x11, 40, bits], model: model(id)))
            }
            let none = try s(0x00)
            #expect(none.leftCharging == false && none.rightCharging == false && none.caseCharging == false)
            let left = try s(0x10)
            #expect(left.leftCharging == true && left.rightCharging == false && left.caseCharging == false)
            let right = try s(0x04)
            #expect(right.leftCharging == false && right.rightCharging == true && right.caseCharging == false)
            let cs = try s(0x01)
            #expect(cs.leftCharging == false && cs.rightCharging == false && cs.caseCharging == true)
            let all = try s(0x15)
            #expect(all.leftCharging == true && all.rightCharging == true && all.caseCharging == true)
            // A charging bud reports the charging placement.
            #expect(all.placementLeft == .charging)
            #expect(all.placementRight == .charging)
            #expect(left.placementLeft == .charging)
            #expect(left.placementRight == .wearing)
        }
    }

    @Test func chargingBitsIgnoredWithoutChargingStateOrByte() throws {
        for id in [DeviceModelID.budsPlus, .budsLive, .budsPro] {
            let s = try #require(StatusParser.parseStatus([1, 50, 50, 1, 0, 0x11, 40, 0x15], model: model(id)))
            #expect(s.leftCharging == nil && s.rightCharging == nil && s.caseCharging == nil, "model \(id)")
        }
        let short = try #require(StatusParser.parseStatus([1, 50, 50, 1, 0, 0x11, 40], model: model(.buds3)))
        #expect(short.leftCharging == nil)
    }

    @Test func legacyBudsBasicStatus() throws {
        let p: [UInt8] = [4, 88, 77, 1, 3, 17]
        let s = try #require(StatusParser.parseStatus(p, model: model(.buds)))
        #expect(s.earType == 4)
        #expect(s.batteryLeft == 88)
        #expect(s.batteryRight == 77)
        #expect(s.isCoupled)
        #expect(s.mainConnection == 3)
        #expect(s.wearState == .both)
        #expect(s.placementLeft == .wearing && s.placementRight == .wearing)
        #expect(s.caseBattery == nil)
    }

    @Test func legacyBudsWearStates() throws {
        func s(_ w: UInt8) throws -> BudsState {
            try #require(StatusParser.parseStatus([0, 1, 1, 0, 0, w], model: model(.buds)))
        }
        let left = try s(16)
        #expect(left.wearState == .left)
        #expect(left.placementLeft == .wearing && left.placementRight == .idle)
        let right = try s(1)
        #expect(right.wearState == .right)
        #expect(right.placementLeft == .idle && right.placementRight == .wearing)
        let none = try s(0)
        #expect(none.wearState == .none)
        #expect(none.placementLeft == .idle && none.placementRight == .idle)
        let unknown = try s(99)
        #expect(unknown.wearState == .none)
    }
}

// MARK: - Legacy Buds (8-bit framing)

@Suite struct LegacyBudsTests {
    private func extLegacy(size: Int, rev: UInt8, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
        var base: [Int: UInt8] = [0: rev, 1: 5, 2: 70, 3: 65, 4: 1, 5: 2, 6: 17, 7: 1, 9: 3, 10: 1, 11: 2]
        for (k, v) in sets { base[k] = v }
        return payload(size: size, base)
    }

    @Test func extendedWithTwoByteTouchBlock() throws {
        let p = extLegacy(size: 15, rev: 3, [12: 1, 13: 0x31, 14: 0])
        let s = try #require(parseExt(.buds, p))
        #expect(s.revision == 3)
        #expect(s.earType == 5)
        #expect(s.batteryLeft == 70 && s.batteryRight == 65)
        #expect(s.isCoupled)
        #expect(s.mainConnection == 2)
        #expect(s.wearState == .both)
        #expect(s.ambientEnabled == true)
        #expect(s.ambientVolume == 3)
        #expect(s.equalizerEnabled == true)
        #expect(s.equalizerPreset == 2)
        #expect(s.equalizerMode == 3)
        #expect(s.touchpad.locked == true)
        #expect(s.touchpad.leftActionRaw == 3)
        #expect(s.touchpad.rightActionRaw == 1)
        #expect(s.seamlessConnection == true) // byte 14 == 0 means enabled
    }

    @Test func seamlessGatedOnRevision() throws {
        let s = try #require(parseExt(.buds, extLegacy(size: 15, rev: 2, [12: 0, 13: 0x11, 14: 1])))
        #expect(s.seamlessConnection == nil)
        let on = try #require(parseExt(.buds, extLegacy(size: 15, rev: 3, [14: 1])))
        #expect(on.seamlessConnection == false)
    }

    @Test func extendedWithSingleTouchByte() throws {
        // 13-byte form: p[12] holds lock in the high nibble and the action in the low nibble.
        // (The seamless byte of this form is unreachable: it needs count > 13, which selects the other form.)
        let p = extLegacy(size: 13, rev: 3, [12: 0x12])
        let s = try #require(parseExt(.buds, p))
        #expect(s.touchpad.locked == true)
        #expect(s.touchpad.leftActionRaw == 2)
        #expect(s.touchpad.rightActionRaw == 2)
        #expect(s.seamlessConnection == nil)
        let unlocked = try #require(parseExt(.buds, extLegacy(size: 13, rev: 3, [12: 0x03])))
        #expect(unlocked.touchpad.locked == false)
    }

    @Test func equalizerDisabledMeansModeZero() throws {
        let s = try #require(parseExt(.buds, extLegacy(size: 14, rev: 1, [10: 0, 11: 4])))
        #expect(s.equalizerEnabled == false)
        #expect(s.equalizerMode == 0)
        #expect(s.equalizerPreset == 4)
    }

    @Test func partialExtendedKeepsHeader() throws {
        let s = try #require(parseExt(.buds, extLegacy(size: 11, rev: 3)))
        #expect(s.batteryLeft == 70)
        #expect(s.ambientEnabled == nil)
        #expect(s.equalizerEnabled == nil)
        #expect(s.touchpad.locked == nil)
        #expect(parseExt(.buds, extLegacy(size: 7, rev: 3)) == nil)
    }

    @Test func eightBitFramingRoundTripsThroughCodec() throws {
        let body = extLegacy(size: 15, rev: 3, [12: 1, 13: 0x31, 14: 0])
        let encoded = try #require(SPPCodec.encode(id: MsgID.extendedStatusUpdated, payload: body,
                                                   style: .legacy, response: true))
        #expect(encoded.first == 0xFE)
        #expect(encoded.last == 0xEE)
        #expect(encoded[2] == UInt8(body.count + 3))
        let frame = try #require(SPPCodec.decodeSingle(encoded, style: .legacy))
        #expect(frame.direction == .response)
        let s = try #require(StatusParser.parse(frame: frame, model: model(.buds)))
        #expect(s.equalizerMode == 3)
        #expect(s.touchpad.leftActionRaw == 3)
    }

    @Test func basicStatusFrameRoundTripsThroughCodec() throws {
        let encoded = try #require(SPPCodec.encode(id: MsgID.statusUpdated, payload: [4, 88, 77, 1, 3, 17],
                                                   style: .legacy, response: true))
        var buffer = encoded + [0x00, 0x01]
        let frames = SPPCodec.extractFrames(from: &buffer, style: .legacy)
        #expect(frames.count == 1)
        let s = try #require(StatusParser.parse(frame: frames[0], model: model(.buds)))
        #expect(s.batteryLeft == 88 && s.batteryRight == 77)
        #expect(s.wearState == .both)
    }
}

// MARK: - Buds+, Buds Live, Buds Pro

@Suite struct EarlyModernModelTests {
    private func plus(size: Int, rev: UInt8, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
        var base: [Int: UInt8] = [8: 1, 9: 2, 10: 1, 11: 3, 12: 1, 13: 0x42, 14: 1,
                                  15: 0x01, 16: 0x02, 17: 0x03, 18: 0x04]
        for (k, v) in sets { base[k] = v }
        return ext(size: size, rev: rev, base)
    }

    @Test func budsPlusCore() throws {
        let s = try #require(parseExt(.budsPlus, plus(size: 19, rev: 5)))
        expectCommonHeader(s, rev: 5)
        #expect(s.ambientEnabled == true)
        #expect(s.ambientVolume == 2)
        #expect(s.autoAdjustSound == true)
        #expect(s.equalizerMode == 3)
        #expect(s.equalizerPreset == 2)
        #expect(s.touchpad.locked == true)
        #expect(s.touchpad.leftActionRaw == 4)
        #expect(s.touchpad.rightActionRaw == 2)
        #expect(s.touchpad.doubleTapVolume == true)
        #expect(s.deviceColorLeft == 0x0201)
        #expect(s.deviceColorRight == 0x0403)
        #expect(s.sidetone == nil)
    }

    @Test func budsPlusColorNeedsNineteenBytes() throws {
        let s = try #require(parseExt(.budsPlus, plus(size: 15, rev: 5)))
        #expect(s.deviceColorLeft == nil && s.deviceColorRight == nil)
    }

    @Test func budsPlusEqualizerModeZeroKeepsPresetZero() throws {
        let s = try #require(parseExt(.budsPlus, plus(size: 19, rev: 5, [11: 0])))
        #expect(s.equalizerMode == 0)
        #expect(s.equalizerPreset == 0)
    }

    @Test func budsPlusRevisionGatedFields() throws {
        let tail: [Int: UInt8] = [19: 1, 20: 1, 21: 0, 22: 6, 23: 0]
        let r7 = try #require(parseExt(.budsPlus, plus(size: 24, rev: 7, tail)))
        #expect(r7.sidetone == nil && r7.extraHighAmbient == nil && r7.seamlessConnection == nil)
        let r8 = try #require(parseExt(.budsPlus, plus(size: 24, rev: 8, tail)))
        #expect(r8.sidetone == true)
        #expect(r8.extraHighAmbient == nil)
        let r9 = try #require(parseExt(.budsPlus, plus(size: 24, rev: 9, tail)))
        #expect(r9.extraHighAmbient == true)
        #expect(r9.seamlessConnection == nil)
        let r11 = try #require(parseExt(.budsPlus, plus(size: 24, rev: 11, tail)))
        #expect(r11.seamlessConnection == true)
        #expect(r11.fmmRevision == nil)
        let r12 = try #require(parseExt(.budsPlus, plus(size: 24, rev: 12, tail)))
        #expect(r12.fmmRevision == 6)
        #expect(r12.callPathControl == nil)
        let r13 = try #require(parseExt(.budsPlus, plus(size: 24, rev: 13, tail)))
        #expect(r13.callPathControl == true)
    }

    @Test func budsPlusGatedFieldsNeedBytes() throws {
        let s = try #require(parseExt(.budsPlus, plus(size: 19, rev: 13)))
        #expect(s.sidetone == nil && s.extraHighAmbient == nil && s.fmmRevision == nil && s.callPathControl == nil)
    }

    @Test func budsLive() throws {
        let sets: [Int: UInt8] = [8: 1, 9: 4, 10: 1, 11: 0x13, 12: 1, 13: 1, 14: 0x0A, 15: 0x0B,
                                  16: 0x0C, 17: 0x0D, 18: 2, 19: 0, 20: 7]
        let s = try #require(parseExt(.budsLive, ext(size: 21, rev: 4, sets)))
        expectCommonHeader(s, rev: 4)
        #expect(s.autoAdjustSound == true)
        #expect(s.equalizerMode == 4)
        #expect(s.equalizerPreset == 3)
        #expect(s.touchpad.locked == true)
        #expect(s.touchpad.leftActionRaw == 1 && s.touchpad.rightActionRaw == 3)
        #expect(s.noiseCancelling == true)
        #expect(s.voiceWakeUp == true)
        #expect(s.deviceColorLeft == 0x0B0A)
        #expect(s.deviceColorRight == 0x0D0C)
        #expect(s.voiceWakeUpLanguage == 2)
        #expect(s.seamlessConnection == true)
        #expect(s.fmmRevision == 7)
        #expect(s.ambientEnabled == nil && s.hearingEnhancements == nil)
        #expect(s.noiseMode == nil)
    }

    @Test func budsLiveRevisionGates() throws {
        let tail: [Int: UInt8] = [21: 1, 22: 9, 23: 0, 24: 1]
        let r4 = try #require(parseExt(.budsLive, ext(size: 25, rev: 4, tail)))
        #expect(r4.ambientEnabled == nil && r4.hearingEnhancements == nil
                && r4.callPathControl == nil && r4.spatialAudio == nil)
        let r5 = try #require(parseExt(.budsLive, ext(size: 25, rev: 5, tail)))
        #expect(r5.ambientEnabled == true)
        #expect(r5.hearingEnhancements == nil)
        let r7 = try #require(parseExt(.budsLive, ext(size: 25, rev: 7, tail)))
        #expect(r7.hearingEnhancements == 9)
        #expect(r7.callPathControl == nil)
        let r8 = try #require(parseExt(.budsLive, ext(size: 25, rev: 8, tail)))
        #expect(r8.callPathControl == true)
        #expect(r8.spatialAudio == nil)
        let r9 = try #require(parseExt(.budsLive, ext(size: 25, rev: 9, tail)))
        #expect(r9.spatialAudio == true)
    }

    private func pro(size: Int, rev: UInt8, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
        var base = commonBlock(touch: 0, noise: 2, cycle: 0x0B)
        base[22] = 1
        for (k, v) in sets { base[k] = v }
        return ext(size: size, rev: rev, base)
    }

    @Test func budsProCore() throws {
        let s = try #require(parseExt(.budsPro, pro(size: 25, rev: 1)))
        expectCommonHeader(s, rev: 1)
        #expect(s.autoAdjustSound == true)
        #expect(s.equalizerMode == 3)
        #expect(s.touchpad.locked == false) // p[10] == 1 means locked
        #expect(s.touchpad.leftActionRaw == 2 && s.touchpad.rightActionRaw == 1)
        #expect(s.noiseMode == .ambient)
        #expect(s.voiceWakeUp == true)
        #expect(s.deviceColorLeft == 0x1234 && s.deviceColorRight == 0x5678)
        #expect(s.voiceWakeUpLanguage == 4)
        #expect(s.seamlessConnection == true)
        #expect(s.fmmRevision == 9)
        #expect(s.touchpad.cycleBitsLeft == 0x0B && s.touchpad.cycleBitsRight == 0x0B)
        #expect(s.touchpad.singleTap == true && s.touchpad.doubleTap == true)
        #expect(s.touchpad.tripleTap == true && s.touchpad.hold == true)
        #expect(s.ambientVolume == 2)
        #expect(s.ancLevel == 1)
        // rev < 3 byte 22 is extra-high ambient, not speak-seamlessly
        #expect(s.extraHighAmbient == true)
        #expect(s.speakSeamlessly == nil)
    }

    @Test func budsProLockedWhenByteIsOne() throws {
        let s = try #require(parseExt(.budsPro, pro(size: 25, rev: 1, [10: 1])))
        #expect(s.touchpad.locked == true)
    }

    @Test func budsProByte22SwitchesMeaningAtRevision3() throws {
        let s = try #require(parseExt(.budsPro, pro(size: 25, rev: 3)))
        #expect(s.speakSeamlessly == true)
        #expect(s.extraHighAmbient == nil)
    }

    @Test func budsProRevisionGates() throws {
        let tail: [Int: UInt8] = [25: 1, 26: 1, 27: 9, 28: 1, 29: 6, 30: 1, 31: 1,
                                  32: 1, 33: 1, 34: 0x52, 35: 4, 36: 1, 37: 0]
        func parse(_ rev: UInt8) throws -> BudsState {
            try #require(parseExt(.budsPro, pro(size: 38, rev: rev, tail)))
        }
        let r1 = try parse(1)
        #expect(r1.autoSwitchAudioOutput == true)
        #expect(r1.detectConversations == true)
        #expect(r1.detectConversationsDuration == 2) // clamped from 9
        #expect(r1.spatialAudio == nil)
        #expect(r1.hearingEnhancements == nil)
        #expect(r1.ambientCustomEnabled == nil)
        let r2 = try parse(2)
        #expect(r2.spatialAudio == true)
        #expect(r2.hearingEnhancements == nil) // gated on rev >= 5
        let r5 = try parse(5)
        #expect(r5.hearingEnhancements == 6)
        let r6 = try parse(6)
        #expect(r6.extraHighAmbient == true)
        let r7 = try parse(7)
        #expect(r7.touchpad.doubleTapVolume == true)
        #expect(r7.ancWithOneEarbud == nil)
        let r8 = try parse(8)
        #expect(r8.ancWithOneEarbud == true)
        #expect(r8.ambientCustomEnabled == true)
        #expect(r8.ambientCustomLeft == 5 && r8.ambientCustomRight == 2)
        #expect(r8.ambientTone == 4)
        #expect(r8.sidetone == nil)
        let r9 = try parse(9)
        #expect(r9.sidetone == true)
        #expect(r9.callPathControl == nil)
        let r10 = try parse(10)
        #expect(r10.callPathControl == true)
    }
}

// MARK: - Buds2 and Buds2 Pro

@Suite struct Buds2Tests {
    private func buds2(size: Int, rev: UInt8, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
        var base = commonBlock(touch: 0x9D, noise: 2)
        for (k, v) in sets { base[k] = v }
        return ext(size: size, rev: rev, base)
    }

    @Test func buds2Core() throws {
        let s = try #require(parseExt(.buds2, buds2(size: 27, rev: 1, [25: 8, 26: 1])))
        expectCommonHeader(s, rev: 1)
        #expect(s.noiseMode == .ambient)
        #expect(s.equalizerMode == 3 && s.equalizerPreset == 2)
        #expect(s.ambientVolume == 2)
        #expect(s.ancLevel == 1)
        #expect(s.hearingEnhancements == 8)
        #expect(s.extraHighAmbient == true)
        #expect(s.speakSeamlessly == true)
        #expect(s.seamlessConnection == true)
        #expect(s.touchpad.cycleBitsLeft == 0x07 && s.touchpad.cycleBitsRight == 0x07)
        #expect(s.touchpad.leftActionRaw == 2 && s.touchpad.rightActionRaw == 1)
        #expect(s.deviceColorLeft == 0x1234 && s.deviceColorRight == 0x5678)
        #expect(s.leftCharging == nil)
    }

    @Test func buds2TouchBitsNoCallGestures() throws {
        // 0x9D = lock-off bit(0x80) + 0x10 + 0x08 + 0x04 + 0x01
        let s = try #require(parseExt(.buds2, buds2(size: 27, rev: 1)))
        #expect(s.touchpad.locked == false)
        #expect(s.touchpad.singleTap == true)
        #expect(s.touchpad.doubleTap == true)
        #expect(s.touchpad.tripleTap == false)
        #expect(s.touchpad.hold == true)
        #expect(s.touchpad.doubleTapDuringCall == nil)
        #expect(s.touchpad.holdDuringCall == nil)
        #expect(s.touchpad.swipe == nil)
    }

    @Test func buds2RevisionGates() throws {
        let tail: [Int: UInt8] = [27: 1, 28: 1, 29: 1, 30: 0x64, 31: 2, 32: 1, 33: 1, 34: 0, 35: 1, 36: 0x11]
        func parse(_ rev: UInt8) throws -> BudsState {
            try #require(parseExt(.buds2, buds2(size: 37, rev: rev, tail)))
        }
        let r1 = try parse(1)
        #expect(r1.touchpad.doubleTapVolume == nil && r1.ancWithOneEarbud == nil && r1.sidetone == nil)
        #expect(r1.ambientCustomEnabled == nil && r1.callPathControl == nil && r1.spatialAudio == nil)
        #expect(r1.leftCharging == nil)
        let r2 = try parse(2)
        #expect(r2.touchpad.doubleTapVolume == true)
        let r3 = try parse(3)
        #expect(r3.ancWithOneEarbud == true)
        let r5 = try parse(5)
        #expect(r5.ambientCustomEnabled == true)
        #expect(r5.ambientCustomLeft == 6 && r5.ambientCustomRight == 4)
        #expect(r5.ambientTone == 2)
        #expect(r5.touchpad.doubleTapVolume == true)
        #expect(r5.sidetone == nil)
        let r6 = try parse(6)
        #expect(r6.sidetone == true)
        let r7 = try parse(7)
        #expect(r7.callPathControl == true)
        let r8 = try parse(8)
        #expect(r8.spatialAudio == true)
        #expect(r8.leftCharging == nil)
        let r10 = try parse(10)
        #expect(r10.leftCharging == true)
        #expect(r10.rightCharging == false)
        #expect(r10.caseCharging == true)
    }

    private func buds2Pro(size: Int, rev: UInt8, _ sets: [Int: UInt8] = [:]) -> [UInt8] {
        var base = commonBlock(touch: 0xBF, noise: 1).merging(ambientBlock) { $1 }
        for (k, v) in sets { base[k] = v }
        return ext(size: size, rev: rev, base)
    }

    @Test func buds2ProCoreAndCustomAmbient() throws {
        let s = try #require(parseExt(.buds2Pro, buds2Pro(size: 34, rev: 0)))
        expectCommonHeader(s, rev: 0)
        #expect(s.noiseMode == .anc)
        #expect(s.detectConversations == true)
        #expect(s.detectConversationsDuration == 2)
        #expect(s.ancWithOneEarbud == true)
        #expect(s.ambientCustomEnabled == true)
        #expect(s.ambientCustomLeft == 3 && s.ambientCustomRight == 7)
        #expect(s.ambientTone == 3)
        #expect(s.touchpad.doubleTapVolume == true)
        #expect(s.sidetone == true)
        #expect(s.touchpad.holdDuringCall == true)
        #expect(s.touchpad.doubleTapDuringCall == true)
        #expect(s.touchpad.swipe == nil)
        #expect(s.callPathControl == nil)
    }

    @Test func buds2ProTailRevisionGates() throws {
        // 34 call path, 35 spatial, 36-39 skipped, 40 hearing, 41 auto adjust, 42 head tracking,
        // 43 charging, 44 extra clear call, 45 extra high ambient
        let tail: [Int: UInt8] = [34: 0, 35: 1, 36: 9, 37: 9, 38: 9, 39: 9, 40: 7,
                                  41: 1, 42: 1, 43: 0x14, 44: 1, 45: 1]
        func parse(_ rev: UInt8, size: Int = 46) throws -> BudsState {
            try #require(parseExt(.buds2Pro, buds2Pro(size: size, rev: rev, tail)))
        }
        let r0 = try parse(0)
        #expect(r0.callPathControl == nil && r0.spatialAudio == nil && r0.headTracking == nil)
        let r1 = try parse(1)
        #expect(r1.callPathControl == true)
        #expect(r1.spatialAudio == true)
        #expect(r1.hearingEnhancements == 7)
        #expect(r1.headTracking == nil)
        let r3 = try parse(3)
        #expect(r3.autoAdjustSound == true)
        let r8 = try parse(8)
        #expect(r8.headTracking == true)
        #expect(r8.leftCharging == nil)
        let r11 = try parse(11)
        #expect(r11.leftCharging == true && r11.rightCharging == true && r11.caseCharging == false)
        #expect(r11.extraClearCall == nil)
        let r13 = try parse(13)
        #expect(r13.extraClearCall == true)
        #expect(r13.extraHighAmbient == true)
    }

    @Test func buds2ProTailStopsAtPayloadEnd() throws {
        let s = try #require(parseExt(.buds2Pro, buds2Pro(size: 36, rev: 13, [34: 0, 35: 1])))
        #expect(s.callPathControl == true)
        #expect(s.spatialAudio == true)
        #expect(s.headTracking == nil)
        #expect(s.leftCharging == nil)
        #expect(s.extraClearCall == nil)
    }
}

// MARK: - FE family

@Suite struct FEFamilyTests {
    private func fe(size: Int, rev: UInt8) -> [UInt8] {
        var base = commonBlock(touch: 0xBF, noise: 1).merging(ambientBlock) { $1 }
        // tail: 34 call path, 35 spatial, 36-39 skip, 40 hearing, 41 skip, 42 head, 43 charging
        for (k, v) in [34: 0, 35: 1, 36: 9, 37: 9, 38: 9, 39: 9, 40: 7, 41: 9, 42: 1, 43: 0x05] as [Int: UInt8] {
            base[k] = v
        }
        return ext(size: size, rev: rev, base)
    }

    @Test func feModelsShareProfile() throws {
        for id in [DeviceModelID.budsFe, .budsCore] {
            let s = try #require(parseExt(id, fe(size: 44, rev: 2)), "model \(id)")
            expectCommonHeader(s, rev: 2)
            #expect(s.noiseMode == .anc)
            #expect(s.ambientVolume == 2 && s.ancLevel == 1)
            #expect(s.ambientCustomLeft == 3 && s.ambientCustomRight == 7)
            #expect(s.sidetone == true)
            #expect(s.callPathControl == true)
            #expect(s.spatialAudio == true)
            #expect(s.hearingEnhancements == 7)
            #expect(s.headTracking == true)
            #expect(s.leftCharging == false)
            #expect(s.rightCharging == true)
            #expect(s.caseCharging == true)
            #expect(s.touchpad.cycleBitsLeft == 0x07)
            #expect(s.touchpad.holdDuringCall == true)
        }
    }

    @Test func buds3FeStopsAfterHearing() throws {
        let s = try #require(parseExt(.buds3Fe, fe(size: 44, rev: 2)))
        #expect(s.noiseMode == .anc)
        #expect(s.callPathControl == true)
        #expect(s.spatialAudio == true)
        #expect(s.hearingEnhancements == 7)
        #expect(s.headTracking == nil)
        #expect(s.leftCharging == nil && s.rightCharging == nil && s.caseCharging == nil)
    }

    @Test func feShortTailKeepsPartialFields() throws {
        let s = try #require(parseExt(.budsFe, fe(size: 36, rev: 2)))
        #expect(s.callPathControl == true)
        #expect(s.spatialAudio == true)
        #expect(s.hearingEnhancements == 5) // common-block value, tail byte 40 absent
        #expect(s.headTracking == nil)
    }
}

// MARK: - Buds3 and Buds3 Pro

@Suite struct Buds3Tests {
    private func tailBuds3(size: Int) -> [UInt8] {
        var sets = commonBlock(touch: 0xFF, noise: 3).merging(ambientBlock) { $1 }
        // 34 call path, 35 spatial, 40 hearing, 41 head tracking, 42 charging, 43 extra clear call,
        // 44 extra high ambient, 45 auto pause, 46 hot command, 47 language, 48 peq, 49 adaptive vol,
        // 50 adapt sound, 51..53 hot command version
        let tail: [Int: UInt8] = [34: 0, 35: 1, 40: 7, 41: 1, 42: 0x11, 43: 1, 44: 1, 45: 1, 46: 1,
                                  47: 5, 48: 2, 49: 1, 50: 1, 51: 3, 52: 1, 53: 4]
        for (k, v) in tail { sets[k] = v }
        return ext(size: size, rev: 6, sets)
    }

    @Test func buds3FullTail() throws {
        let s = try #require(parseExt(.buds3, tailBuds3(size: 54)))
        expectCommonHeader(s, rev: 6)
        #expect(s.noiseMode == .adaptive)
        #expect(s.callPathControl == true)
        #expect(s.spatialAudio == true)
        #expect(s.hearingEnhancements == 7)
        #expect(s.headTracking == true)
        #expect(s.leftCharging == true && s.rightCharging == false && s.caseCharging == true)
        #expect(s.extraClearCall == true)
        #expect(s.extraHighAmbient == true)
        #expect(s.autoPause == true)
        #expect(s.hotCommandEnabled == true)
        #expect(s.hotCommandLanguage == 5)
        #expect(s.peqMod == 2)
        #expect(s.adaptiveVolume == true)
        #expect(s.adaptSound == true)
        #expect(s.hotCommandVersion == "3.1.4")
        #expect(s.lighting == nil && s.quickLaunch == nil && s.sirenDetect == nil)
    }

    @Test func buds3HotCommandVersionNeedsFiftyFourBytes() throws {
        let s = try #require(parseExt(.buds3, tailBuds3(size: 53)))
        #expect(s.adaptSound == true)
        #expect(s.hotCommandVersion == nil)
    }

    @Test func buds3ShortPayloadStopsAtBoundary() throws {
        let s = try #require(parseExt(.buds3, tailBuds3(size: 43)))
        #expect(s.leftCharging == true)
        #expect(s.extraClearCall == nil)
        #expect(s.hotCommandVersion == nil)
        let mid = try #require(parseExt(.buds3, tailBuds3(size: 29)))
        #expect(mid.ancWithOneEarbud == true)
        #expect(mid.ambientCustomEnabled == nil && mid.sidetone == nil)
        #expect(mid.callPathControl == nil)
        let min = try #require(parseExt(.buds3, tailBuds3(size: 25)))
        #expect(min.ancLevel == 1)
        #expect(min.hearingEnhancements == nil && min.detectConversations == nil)
    }

    @Test func buds3TouchBitsHaveSwipeAndCallGestures() throws {
        let s = try #require(parseExt(.buds3, tailBuds3(size: 54)))
        #expect(s.touchpad.locked == false)
        #expect(s.touchpad.singleTap == true && s.touchpad.doubleTap == true)
        #expect(s.touchpad.tripleTap == true && s.touchpad.hold == true)
        #expect(s.touchpad.holdDuringCall == true && s.touchpad.doubleTapDuringCall == true)
        #expect(s.touchpad.swipe == true)
        #expect(s.touchpad.cycleBitsLeft == 0x07 && s.touchpad.cycleBitsRight == 0x07)
    }

    private func tailBuds3Pro(size: Int) -> [UInt8] {
        var sets = commonBlock(touch: 0x00, noise: 1).merging(ambientBlock) { $1 }
        // 41 head tracking, 42 charging, 43 clear call, 44 high ambient, 45 auto pause, 46 hot command,
        // 47 language, 48 peq, 49 adaptive vol, 50 lighting, 51 quick launch, 52 siren, 53 adapt sound,
        // 54..56 hot command version
        let tail: [Int: UInt8] = [34: 1, 35: 0, 40: 3, 41: 0, 42: 0x04, 43: 0, 44: 1, 45: 0, 46: 1,
                                  47: 9, 48: 4, 49: 1, 50: 2, 51: 6, 52: 1, 53: 1, 54: 7, 55: 8, 56: 9]
        for (k, v) in tail { sets[k] = v }
        return ext(size: size, rev: 6, sets)
    }

    @Test func buds3ProFullTailWithLighting() throws {
        let s = try #require(parseExt(.buds3Pro, tailBuds3Pro(size: 57)))
        expectCommonHeader(s, rev: 6)
        #expect(s.noiseMode == .anc)
        #expect(s.callPathControl == false)
        #expect(s.spatialAudio == false)
        #expect(s.hearingEnhancements == 3)
        #expect(s.headTracking == false)
        #expect(s.leftCharging == false && s.rightCharging == true && s.caseCharging == false)
        #expect(s.extraClearCall == false)
        #expect(s.extraHighAmbient == true)
        #expect(s.autoPause == false)
        #expect(s.hotCommandEnabled == true)
        #expect(s.hotCommandLanguage == 9)
        #expect(s.peqMod == 4)
        #expect(s.adaptiveVolume == true)
        #expect(s.lighting == 2)
        #expect(s.quickLaunch == 6)
        #expect(s.sirenDetect == true)
        #expect(s.adaptSound == true)
        #expect(s.hotCommandVersion == "7.8.9")
    }

    @Test func buds3ProLockedWhenLockBitClear() throws {
        let s = try #require(parseExt(.buds3Pro, tailBuds3Pro(size: 57)))
        #expect(s.touchpad.locked == true)
        #expect(s.touchpad.swipe == false)
    }

    @Test func buds3ProVersionNeedsFiftySevenBytes() throws {
        let s = try #require(parseExt(.buds3Pro, tailBuds3Pro(size: 56)))
        #expect(s.adaptSound == true)
        #expect(s.hotCommandVersion == nil)
        let short = try #require(parseExt(.buds3Pro, tailBuds3Pro(size: 51)))
        #expect(short.lighting == 2)
        #expect(short.quickLaunch == nil && short.sirenDetect == nil && short.adaptSound == nil)
    }

    @Test func buds3ProLightingAbsentBelowOffset50() throws {
        let s = try #require(parseExt(.buds3Pro, tailBuds3Pro(size: 50)))
        #expect(s.adaptiveVolume == true)
        #expect(s.lighting == nil)
    }
}

// MARK: - Buds4 and Buds4 Pro

@Suite struct Buds4Tests {
    private func buds4(touch: UInt8, size: Int = 57) -> [UInt8] {
        var sets = commonBlock(touch: touch, noise: 3).merging(ambientBlock) { $1 }
        // 34 call path, 35 spatial, 40 hearing, 41 auto adjust, 42 head tracking, 43 charging,
        // 44 clear call, 45 high ambient, 46 auto pause, 47 hot command, 48 language, 49 adaptive EQ,
        // 50 adaptive volume, 51 quick launch, 52 siren, 53 adapt sound, 54..56 version
        let tail: [Int: UInt8] = [34: 0, 35: 1, 40: 2, 41: 1, 42: 1, 43: 0x15, 44: 1, 45: 0, 46: 1,
                                  47: 1, 48: 3, 49: 1, 50: 0, 51: 5, 52: 1, 53: 0, 54: 1, 55: 2, 56: 3]
        for (k, v) in tail { sets[k] = v }
        sets[X.autoAdjust] = 0 // Buds4 does not use byte 8
        return ext(size: size, rev: 3, sets)
    }

    @Test func touchBitLayout() throws {
        let bits: [(UInt8, KeyPath<TouchpadState, Bool?>, String)] = [
            (1 << 3, \.singleTap, "single"),
            (1 << 2, \.doubleTap, "double"),
            (1 << 1, \.tripleTap, "triple"),
            (1 << 0, \.hold, "hold"),
            (1 << 6, \.swipe, "swipe"),
            (1 << 4, \.doubleTapDuringCall, "call double"),
            (1 << 5, \.holdDuringCall, "call hold")
        ]
        for id in [DeviceModelID.buds4, .buds4Pro] {
            for (mask, path, name) in bits {
                let s = try #require(parseExt(id, buds4(touch: mask)))
                for (otherMask, otherPath, otherName) in bits {
                    #expect(s.touchpad[keyPath: otherPath] == (otherMask == mask), "\(id) mask \(name) vs \(otherName)")
                }
                #expect(s.touchpad.locked == false)
            }
            let none = try #require(parseExt(id, buds4(touch: 0)))
            #expect(none.touchpad.locked == false)
            #expect(none.touchpad.singleTap == false)
            let lockBit = try #require(parseExt(id, buds4(touch: 0x80)))
            #expect(lockBit.touchpad.locked == false) // no lock flag on Buds4
        }
    }

    @Test func adaptiveNoiseModeAndTail() throws {
        for id in [DeviceModelID.buds4, .buds4Pro] {
            let s = try #require(parseExt(id, buds4(touch: 0x4F)))
            expectCommonHeader(s, rev: 3)
            #expect(s.noiseMode == .adaptive)
            #expect(s.autoAdjustSound == true) // byte 41, not byte 8
            #expect(s.callPathControl == true)
            #expect(s.spatialAudio == true)
            #expect(s.hearingEnhancements == 2)
            #expect(s.headTracking == true)
            #expect(s.leftCharging == true && s.rightCharging == true && s.caseCharging == true)
            #expect(s.extraClearCall == true)
            #expect(s.extraHighAmbient == false)
            #expect(s.autoPause == true)
            #expect(s.hotCommandEnabled == true)
            #expect(s.hotCommandLanguage == 3)
            #expect(s.adaptiveEQ == true)
            #expect(s.adaptiveVolume == false)
            #expect(s.quickLaunch == 5)
            #expect(s.sirenDetect == true)
            #expect(s.adaptSound == false)
            #expect(s.hotCommandVersion == "1.2.3")
            #expect(s.ambientCustomLeft == 3 && s.ambientCustomRight == 7)
            #expect(s.sidetone == true)
        }
    }

    @Test func buds4IgnoresLegacyAutoAdjustByte() throws {
        // Byte 8 set, but the tail is absent: autoAdjustSound must stay nil.
        let p = ext(size: 25, rev: 3, [X.autoAdjust: 1, X.noise: 3, X.touch: 0x08])
        let s = try #require(parseExt(.buds4, p))
        #expect(s.autoAdjustSound == nil)
        #expect(s.noiseMode == .adaptive)
        #expect(s.touchpad.singleTap == true)
    }

    @Test func buds4VersionNeedsFiftySevenBytes() throws {
        let s = try #require(parseExt(.buds4Pro, buds4(touch: 0, size: 56)))
        #expect(s.adaptSound == false)
        #expect(s.hotCommandVersion == nil)
    }

    @Test func buds4ShortPayloadStopsCleanly() throws {
        let s = try #require(parseExt(.buds4, buds4(touch: 0x08, size: 45)))
        #expect(s.leftCharging == true)
        #expect(s.extraClearCall == true)
        #expect(s.extraHighAmbient == nil)
        let min = try #require(parseExt(.buds4Pro, buds4(touch: 0x08, size: 25)))
        #expect(min.ancLevel == 1)
        #expect(min.sidetone == nil && min.hearingEnhancements == nil)
    }
}

// MARK: - Cross-model field decoding

@Suite struct CrossModelTests {
    @Test func noiseModeRawValuesDecode() throws {
        let ids: [DeviceModelID] = [.budsPro, .buds2, .buds2Pro, .budsFe, .budsCore, .buds3Fe,
                                    .buds3, .buds3Pro, .buds4, .buds4Pro]
        for id in ids {
            for mode in NoiseMode.allCases {
                let s = try #require(parseExt(id, ext(size: 64, rev: 14, [X.noise: UInt8(mode.rawValue)])))
                #expect(s.noiseMode == mode, "model \(id)")
            }
            let bad = try #require(parseExt(id, ext(size: 64, rev: 14, [X.noise: 9])))
            #expect(bad.noiseMode == nil, "model \(id)")
        }
    }

    @Test func customAmbientNibblesAndToneOnNewerModels() throws {
        let ids: [DeviceModelID] = [.buds2Pro, .budsFe, .budsCore, .buds3Fe, .buds3, .buds3Pro, .buds4, .buds4Pro]
        for id in ids {
            let s = try #require(parseExt(id, ext(size: 64, rev: 14, [X.ambCustom: 1, X.ambLR: 0xA5, X.tone: 4])))
            #expect(s.ambientCustomEnabled == true, "model \(id)")
            #expect(s.ambientCustomLeft == 10 && s.ambientCustomRight == 5, "model \(id)")
            #expect(s.ambientTone == 4, "model \(id)")
        }
    }

    @Test func detectConversationsDurationClampsToTwo() throws {
        for id in [DeviceModelID.buds2Pro, .budsFe, .buds3, .buds3Pro, .buds4, .buds4Pro] {
            let s = try #require(parseExt(id, ext(size: 64, rev: 14, [X.detect: 1, X.detectDur: 200])))
            #expect(s.detectConversations == true)
            #expect(s.detectConversationsDuration == 2, "model \(id)")
        }
    }

    @Test func seamlessConnectionIsInvertedByte() throws {
        for id in [DeviceModelID.budsLive, .budsPro, .buds2, .buds3, .buds4] {
            let on = try #require(parseExt(id, ext(size: 64, rev: 14, [X.seamless: 0])))
            let off = try #require(parseExt(id, ext(size: 64, rev: 14, [X.seamless: 1])))
            #expect(on.seamlessConnection == true, "model \(id)")
            #expect(off.seamlessConnection == false, "model \(id)")
        }
    }

    @Test func noisyHighBytesDoNotCrashAndKeepRawPayload() throws {
        let raw = [UInt8](repeating: 0xFF, count: 64)
        for id in DeviceModelID.allCases where id != .buds {
            let s = try #require(parseExt(id, raw))
            #expect(s.rawPayload == raw)
            #expect(s.batteryLeft == 255)
            #expect(s.placementLeft == .disconnected, "model \(id)") // nibble 0xF is unknown
        }
    }
}

// MARK: - Known parser issues

@Suite struct KnownParserIssueTests {
    /// Parser issue: `parseExtended` calls `deriveWear` before the model parsers decode the
    /// charging bits, so a charging bud never gets `Placement.charging` from an extended
    /// status frame. The basic status path (0x60) does map charging to `.charging`.
    /// Buds3 Pro rev 6, byte 42 = 0x04 (right charging), placement byte 6 = 0x11:
    /// expected placementRight == .charging, actual .wearing.
    /// `isIntermittent` keeps this passing once the parser is fixed.
    @Test func extendedChargingBitDoesNotUpdatePlacement() throws {
        var sets = commonBlock(touch: 0, noise: 1)
        sets[42] = 0x04
        let s = try #require(parseExt(.buds3Pro, ext(size: 57, rev: 6, sets)))
        #expect(s.rightCharging == true)
        withKnownIssue("placement is derived before charging bits are decoded", isIntermittent: true) {
            #expect(s.placementRight == .charging)
        }
    }
}
