import SwiftUI
import BudsKit

/// Advanced controls shown in the Controls settings tab. Keeping these out of
/// the popover is deliberate: the menu bar is for the two or three things people
/// change daily, not every firmware switch.
struct AudioSettingsCard: View {
    @ObservedObject var buds: BudsController

    var body: some View {
        Card(title: "Audio focus", symbol: "hifispeaker.2") {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use this Mac for audio").font(.body.weight(.medium))
                        Text("The buds follow the last device that starts audio")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    Button("Take audio") { buds.claimMacAudio() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
                ToggleRow(title: "Claim when Mac media plays",
                          subtitle: "Watch Now Playing and take audio focus automatically",
                          symbol: "music.note",
                          isOn: Binding(get: { buds.autoClaimAudio },
                                        set: { buds.autoClaimAudio = $0 }))
                Text("macOS uses AAC or SBC. Samsung SSC 24-bit is only available from a Galaxy phone.")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct SoundSettingsCard: View {
    @ObservedObject var buds: BudsController

    var body: some View {
        Card(title: "Sound", symbol: "waveform") {
            VStack(spacing: 8) {
                if buds.has(.ambientVolume), let max = buds.model?.ambientVolumeMax, max > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.wave.1").font(.system(size: 12)).foregroundStyle(.secondary)
                        Text("Ambient volume").font(.body)
                        Slider(value: Binding(get: { Double(buds.ambientVolume) },
                                              set: { buds.setAmbientVolume(Int($0.rounded())) }),
                               in: 0...Double(max), step: 1)
                            .controlSize(.mini)
                        Text("\(buds.ambientVolume)/\(max)")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Divider().opacity(0.5)
                }

                if buds.has(.ambientCustomize) {
                    ToggleRow(title: "Custom ambient sound",
                              subtitle: "Tune each ear and the tone",
                              symbol: "slider.horizontal.3",
                              isOn: Binding(get: { buds.ambientCustomEnabled },
                                            set: { buds.setAmbientCustom(enabled: $0) }))
                    if buds.ambientCustomEnabled {
                        ambientTuning
                    }
                }

                if buds.has(.sidetone) {
                    ToggleRow(title: "Sidetone", subtitle: "Hear your own voice on calls",
                              symbol: "phone.arrow.up.right",
                              isOn: Binding(get: { buds.sidetone }, set: { buds.setSidetone($0) }))
                }
                if buds.has(.extraHighAmbient) {
                    ToggleRow(title: "Extra-high ambient", subtitle: "Boost outside sound",
                              symbol: "speaker.plus",
                              isOn: Binding(get: { buds.extraHighAmbient }, set: { buds.setExtraHighAmbient($0) }))
                }
                if buds.has(.detectConversations) {
                    ToggleRow(title: "Detect conversations",
                              subtitle: "Switch to ambient when you talk",
                              symbol: "person.wave.2",
                              isOn: Binding(get: { buds.detectConversations },
                                            set: { buds.setDetectConversations($0) }))
                    if buds.detectConversations {
                        MenuRow(title: "Resume after", value: durationLabel, options: ["5 seconds", "10 seconds", "15 seconds"]) {
                            buds.setDetectConversationsDuration($0)
                        }
                    }
                }
                if buds.has(.adaptiveVolume) {
                    ToggleRow(title: "Adaptive volume", subtitle: "Match loudness to your surroundings",
                              symbol: "ear.badge.waveform",
                              isOn: Binding(get: { buds.adaptiveVolume }, set: { buds.setAdaptiveVolume($0) }))
                }
                if buds.has(.sirenDetect) {
                    ToggleRow(title: "Siren detect", subtitle: "Lower noise cancellation for sirens",
                              symbol: "light.beacon.max",
                              isOn: Binding(get: { buds.sirenDetect }, set: { buds.setSirenDetect($0) }))
                }
                if buds.has(.autoPause) {
                    ToggleRow(title: "Pause when one earbud is removed",
                              symbol: "pause.circle",
                              isOn: Binding(get: { buds.autoPause }, set: { buds.setAutoPause($0) }))
                }
                if buds.has(.ancWithOneEarbud) {
                    ToggleRow(title: "Noise control with one earbud",
                              symbol: "earbuds",
                              isOn: Binding(get: { buds.ancWithOneEarbud }, set: { buds.setANCWithOneEarbud($0) }))
                }
                if buds.has(.speakSeamlessly) {
                    ToggleRow(title: "Speak seamlessly", subtitle: "Relay your voice to the call",
                              symbol: "waveform.and.person.filled",
                              isOn: Binding(get: { buds.speakSeamlessly }, set: { buds.setSpeakSeamlessly($0) }))
                }
                if buds.has(.seamlessConnection) {
                    ToggleRow(title: "Seamless connection",
                              subtitle: "Hand audio between the earbuds automatically",
                              symbol: "arrow.triangle.2.circlepath",
                              isOn: Binding(get: { buds.seamlessConnection },
                                            set: { buds.setSeamlessConnection($0) }))
                }
                if let callPath = buds.callPathControl {
                    ToggleRow(title: "Call path control", symbol: "phone.arrow.right",
                              isOn: Binding(get: { callPath }, set: { buds.setCallPathControl($0) }))
                }
                if buds.has(.spatialAudio) {
                    ToggleRow(title: "Spatial audio", symbol: "spatial.audio",
                              isOn: Binding(get: { buds.spatialAudio }, set: { buds.setSpatialAudio($0) }))
                }
                if buds.has(.headTracking) {
                    ToggleRow(title: "Head tracking", subtitle: "Keep sound fixed in space",
                              symbol: "airpods.gen3",
                              isOn: Binding(get: { buds.headTracking }, set: { buds.setHeadTracking($0) }))
                }
            }
        }
    }

    /// Left ear, right ear and tone in one aligned grid. Left/right run
    /// 0...sideMax; tone runs 0 (soft) to 4 (clear) with 2 as neutral.
    private var ambientTuning: some View {
        let sideMax = buds.model?.ambientCustomSideMax ?? 2
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                Text("Left ear").font(.subheadline).foregroundStyle(.secondary)
                Stepper(value: Binding(get: { buds.ambientCustomLeft },
                                       set: { buds.setAmbientCustom(enabled: true, left: $0) }),
                        in: 0...sideMax) {
                    Text("\(buds.ambientCustomLeft)/\(sideMax)").font(.subheadline.monospacedDigit())
                }
                .accessibilityLabel("Left ear ambient level")
                .accessibilityValue("\(buds.ambientCustomLeft) of \(sideMax)")
            }
            GridRow {
                Text("Right ear").font(.subheadline).foregroundStyle(.secondary)
                Stepper(value: Binding(get: { buds.ambientCustomRight },
                                       set: { buds.setAmbientCustom(enabled: true, right: $0) }),
                        in: 0...sideMax) {
                    Text("\(buds.ambientCustomRight)/\(sideMax)").font(.subheadline.monospacedDigit())
                }
                .accessibilityLabel("Right ear ambient level")
                .accessibilityValue("\(buds.ambientCustomRight) of \(sideMax)")
            }
            GridRow {
                Text("Tone").font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text("Soft").font(.caption).foregroundStyle(.tertiary)
                    Slider(value: Binding(get: { Double(buds.ambientTone) },
                                          set: { buds.setAmbientCustom(enabled: true, tone: Int($0.rounded())) }),
                           in: 0...Double(DeviceModel.ambientToneMax), step: 1)
                        .controlSize(.mini)
                        .accessibilityLabel("Ambient tone")
                        .accessibilityValue(toneLabel)
                    Text("Clear").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .controlSize(.small)
    }

    private var toneLabel: String {
        switch buds.ambientTone {
        case 0: return "Soft, plus 2"
        case 1: return "Soft, plus 1"
        case 2: return "Neutral"
        case 3: return "Clear, plus 1"
        default: return "Clear, plus 2"
        }
    }

    private var durationLabel: String {
        switch buds.detectConversationsDuration {
        case 1: return "10 seconds"
        case 2: return "15 seconds"
        default: return "5 seconds"
        }
    }
}

struct GesturesSettingsCard: View {
    @ObservedObject var buds: BudsController

    var body: some View {
        Card(title: "Gestures", symbol: "hand.tap") {
            VStack(spacing: 10) {
                if buds.has(.touchLock) {
                    ToggleRow(title: "Lock touchpad", subtitle: "Ignore taps on both earbuds",
                              symbol: "lock",
                              isOn: Binding(get: { buds.touchLocked }, set: { buds.setTouchpadLocked($0) }))
                }

                if let model = buds.model, !model.availableTouchActions.isEmpty {
                    if buds.has(.touchLock) { Divider().opacity(0.5) }
                    touchActionColumns(model.availableTouchActions)
                }

                if buds.has(.advancedTouch) {
                    Divider().opacity(0.5)
                    ToggleRow(title: "Single tap", symbol: "hand.point.up",
                              isOn: Binding(get: { buds.touchSingleTap }, set: { buds.setTouchGesture(single: $0) }))
                    ToggleRow(title: "Double tap", symbol: "hand.tap",
                              isOn: Binding(get: { buds.touchDoubleTap }, set: { buds.setTouchGesture(double: $0) }))
                    ToggleRow(title: "Triple tap", symbol: "hand.tap.fill",
                              isOn: Binding(get: { buds.touchTripleTap }, set: { buds.setTouchGesture(triple: $0) }))
                    ToggleRow(title: "Touch and hold", subtitle: "Actions are set per earbud above",
                              symbol: "hand.point.up.left",
                              isOn: Binding(get: { buds.touchHold }, set: { buds.setTouchGesture(hold: $0) }))
                    if buds.has(.swipeGesture) {
                        ToggleRow(title: "Volume swipe", symbol: "hand.draw",
                                  isOn: Binding(get: { buds.touchSwipe }, set: { buds.setTouchGesture(swipe: $0) }))
                    }
                    if buds.has(.callGestures) {
                        ToggleRow(title: "Double tap during calls", symbol: "phone",
                                  isOn: Binding(get: { buds.touchDoubleTapDuringCall },
                                                set: { buds.setTouchGesture(doubleDuringCall: $0) }))
                        ToggleRow(title: "Hold during calls", symbol: "phone.badge.waveform",
                                  isOn: Binding(get: { buds.touchHoldDuringCall },
                                                set: { buds.setTouchGesture(holdDuringCall: $0) }))
                    }
                }

                if buds.has(.doubleTapVolume) {
                    ToggleRow(title: "Double-tap side to change volume",
                              symbol: "speaker.wave.2",
                              isOn: Binding(get: { buds.doubleTapVolume }, set: { buds.setDoubleTapVolume($0) }))
                }

                if let cap = buds.noiseCycleCapability {
                    Divider().opacity(0.5)
                    NoiseCycleEditor(buds: buds, capability: cap)
                }
            }
        }
    }

    private func touchActionColumns(_ actions: [TouchAction]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "hand.point.up.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                Text("Touch & hold").font(.body)
                Spacer(minLength: 0)
            }
            HStack(alignment: .top, spacing: 10) {
                actionColumn("Left", selection: buds.touchLeftAction, actions: actions) { index in
                    buds.setTouchAction(actions[index], left: true)
                }
                actionColumn("Right", selection: buds.touchRightAction, actions: actions) { index in
                    buds.setTouchAction(actions[index], left: false)
                }
            }
        }
    }

    private func actionColumn(_ side: String, selection: TouchAction,
                              actions: [TouchAction],
                              onSelect: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(side).font(.subheadline).foregroundStyle(.secondary)
            Menu {
                ForEach(actions.indices, id: \.self) { index in
                    Button(actions[index].title) { onSelect(index) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(selection.title)
                        .font(.body)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
                .contentShape(Capsule())
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .accessibilityLabel("Touch and hold \(side.lowercased()) action")
        }
    }
}

/// Chooses which noise modes touch-and-hold cycles through. Buds4 firmware
/// takes any set of two or more modes; earlier models only accept one of the
/// pairs, so those get a menu of pairs instead. Left and right are separate
/// when the protocol supports it.
struct NoiseCycleEditor: View {
    @ObservedObject var buds: BudsController
    let capability: NoiseCycleCapability
    /// Selections that are not yet valid (fewer than two modes). They are kept
    /// here and only sent once they form a valid cycle.
    @State private var drafts: [String: NoiseCycleModes] = [:]

    private var left: NoiseCycleModes { NoiseCycleModes(rawValue: buds.cycleBitsLeft) }
    private var right: NoiseCycleModes { NoiseCycleModes(rawValue: buds.cycleBitsRight) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Touch & hold cycles").font(.body)
            HStack(alignment: .top, spacing: 12) {
                if capability.perSide {
                    side("Left", current: left) { buds.setNoiseCycle(left: $0.rawValue, right: right.rawValue) }
                    side("Right", current: right) { buds.setNoiseCycle(left: left.rawValue, right: $0.rawValue) }
                } else {
                    side("Both earbuds", current: left) { buds.setNoiseCycle(left: $0.rawValue, right: $0.rawValue) }
                }
            }
            if !capability.pairOnly {
                Text("Pick at least two modes.").font(.subheadline).foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private func side(_ title: String, current: NoiseCycleModes,
                      apply: @escaping (NoiseCycleModes) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            if capability.pairOnly {
                Picker(title, selection: Binding(get: { current }, set: apply)) {
                    if !capability.isValid(current) { Text("Not set").tag(current) }
                    ForEach(capability.pairs, id: \.rawValue) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .accessibilityLabel("\(title) touch and hold cycle")
            } else {
                ForEach(capability.modes, id: \.rawValue) { mode in
                    // A valid cycle always keeps at least two modes, so the last
                    // two cannot be unchecked. Until the earbuds report a valid
                    // cycle, picks accumulate in a draft and are sent at two.
                    let shown = capability.isValid(current) ? current : (drafts[title] ?? current)
                    let selected = shown.contains(mode)
                    Toggle(mode.title, isOn: Binding(
                        get: { selected },
                        set: { on in
                            var next = shown
                            if on { next.insert(mode) } else { next.remove(mode) }
                            if capability.isValid(next) {
                                drafts[title] = nil
                                apply(next)
                            } else {
                                drafts[title] = next
                            }
                        }))
                        .toggleStyle(.checkbox)
                        .disabled(selected && shown.count <= 2 && capability.isValid(shown))
                        .accessibilityLabel("\(title) cycle includes \(mode.title)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FindAndFitCard: View {
    @ObservedObject var buds: BudsController

    var body: some View {
        Card(title: "Find & fit", symbol: "location.magnifyingglass") {
            VStack(spacing: 10) {
                if buds.has(.findMyBuds) {
                    HStack(spacing: 10) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Find my earbuds").font(.body.weight(.medium))
                            Text(buds.findMyBudsActive ? "Playing a sound…" : "Loud — take them out of your ears first")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Button(buds.findMyBudsActive ? "Stop" : "Play") {
                            buds.setFindMyBuds(active: !buds.findMyBudsActive)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .tint(buds.findMyBudsActive ? .red : nil)
                    }
                }

                if buds.has(.fitTest) {
                    Divider().opacity(0.5)
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fit test").font(.body.weight(.medium))
                            if let result = buds.fitResult {
                                Text("Left \(fitText(result.left)) · Right \(fitText(result.right))")
                                    .font(.subheadline)
                                    .foregroundStyle(result.left == 1 && result.right == 1 ? .green : .secondary)
                            } else {
                                Text("Check the seal in each ear").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        Button("Test") { buds.runFitTest() }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                    }
                }

                if let multipoint = buds.multipoint, multipoint.supported {
                    Divider().opacity(0.5)
                    HStack {
                        Text("Multipoint").font(.body)
                        Spacer()
                        Text(multipoint.haveDevices ? "Connected to multiple devices" : "Single device")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func fitText(_ value: Int) -> String {
        switch value {
        case 1: return "Good"
        case 0: return "Bad"
        default: return "Failed"
        }
    }
}

struct DeviceSettingsCard: View {
    @ObservedObject var buds: BudsController

    var body: some View {
        Card(title: "Device", symbol: "info.circle") {
            VStack(spacing: 4) {
                KeyValueRow(key: "Model", value: buds.model?.displayName ?? buds.detectedModel?.displayName ?? "Detecting…")
                if let firmware = buds.deviceInfo.firmwareLeft {
                    KeyValueRow(key: "Firmware", value: firmware, mono: true)
                }
                if let right = buds.deviceInfo.firmwareRight, right != buds.deviceInfo.firmwareLeft {
                    KeyValueRow(key: "Firmware (R)", value: right, mono: true)
                }
                if let sku = buds.deviceInfo.skuLeft {
                    KeyValueRow(key: "SKU", value: sku, mono: true)
                }
                if let right = buds.deviceInfo.skuRight, right != buds.deviceInfo.skuLeft {
                    KeyValueRow(key: "SKU (R)", value: right, mono: true)
                }
                if let serial = buds.deviceInfo.serialLeft {
                    KeyValueRow(key: "Serial (L)", value: serial, mono: true)
                }
                if let serial = buds.deviceInfo.serialRight {
                    KeyValueRow(key: "Serial (R)", value: serial, mono: true)
                }
                if buds.has(.cradleSerial), let serial = buds.deviceInfo.cradleSerial {
                    KeyValueRow(key: "Case serial", value: serial, mono: true)
                }
                if buds.has(.cradleSerial), let version = buds.deviceInfo.cradleVersion {
                    KeyValueRow(key: "Case firmware", value: version, mono: true)
                }
                if buds.has(.hotCommand) {
                    KeyValueRow(key: "Voice wake-up", value: buds.hotCommandEnabled ? "On" : "Off")
                }
                if let build = buds.deviceInfo.build {
                    KeyValueRow(key: "Build", value: build, mono: true)
                }
                if let address = buds.address {
                    KeyValueRow(key: "Address", value: address.uppercased(), mono: true)
                }
                if buds.revision > 0 {
                    KeyValueRow(key: "Status revision", value: "\(buds.revision)")
                }
                if let batteryType = buds.batteryType {
                    KeyValueRow(key: "Battery type", value: batteryType)
                }
            }
        }
    }
}
