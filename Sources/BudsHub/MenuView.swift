import AppKit
import SwiftUI
import BudsKit

struct MenuView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var buds: BudsController
    @AppStorage("moreExpanded") private var moreExpanded = false
    @State private var devices: [(address: String, name: String, model: DeviceModel?, connected: Bool)] = []
    @State private var selectedAddress = ""
    @State private var refreshGeneration = 0
    @State private var contentHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel) {
        self.model = model
        self.buds = model.controller
    }

    private var content: some View {
        VStack(spacing: 12) {
            header
            if buds.link == .connected {
                if !buds.availableNoiseModes.isEmpty {
                    noiseControls
                }
                batteries
                VStack(spacing: 0) {
                    Collapsible(expanded: moreExpanded) {
                        MoreControls(buds: buds).padding(.top, 12)
                    }
                }
            } else {
                disconnected
            }
        }
        .padding(14)
    }

    var body: some View {
        GlassBox(spacing: 0) {
            scrollingIfNeeded
        }
        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.74), value: buds.noiseMode)
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: buds.link)
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.82), value: moreExpanded)
        .task {
            if needsDeviceList { refreshDevices() }
        }
        .onChange(of: buds.link) { _, _ in
            if needsDeviceList { refreshDevices() }
        }
    }

    /// Content is measured at its natural height and reported to the panel.
    /// Pinned to the top so a panel that is briefly taller never centres it,
    /// and scrolled when it would not fit on screen.
    @ViewBuilder
    private var scrollingIfNeeded: some View {
        let measured = content
            .frame(width: MenuBarPanelSizer.contentWidth)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                contentHeight = height
                MenuBarPanelSizer.syncHeight(height)
            }
        if contentHeight > MenuBarPanelSizer.maxHeight + 0.5 {
            ScrollView(.vertical, showsIndicators: false) { measured }
                .scrollBounceBehavior(.basedOnSize)
        } else {
            measured.frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// The device picker only exists while no link is being opened, so a
    /// connected or connecting popover never touches Bluetooth (or prompts
    /// for access) just to draw.
    private var needsDeviceList: Bool {
        switch buds.link {
        case .idle, .failed: return true
        case .connecting, .connected: return false
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            BatteryRing(level: buds.link == .connected ? buds.batteryMin : nil,
                        charging: buds.leftBattery?.charging == true || buds.rightBattery?.charging == true,
                        size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(buds.link == .connected ? buds.deviceName : "Buds Hub")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(buds.link == .failed(buds.lastError ?? "") ? .red : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if buds.link == .connected {
                    Button { withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.82)) { moreExpanded.toggle() } } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(moreExpanded ? 180 : 0))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .circleGlass(interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.quiet(.circle, hoverFill: false))
                    .help(moreExpanded ? "Fewer controls" : "Equalizer, gestures, find and device info")
                    .accessibilityLabel(moreExpanded ? "Show fewer controls" : "Show more controls")
                }
                menu
            }
        }
        .padding(.vertical, 10)
    }

    private var subtitle: String {
        switch buds.link {
        case .connected:
            var parts: [String] = []
            if let mode = buds.noiseMode?.shortTitle { parts.append(mode) }
            if let battery = buds.batteryMin { parts.append("\(battery)%") }
            return parts.isEmpty ? (buds.model?.displayName ?? "Connected") : parts.joined(separator: " · ")
        case .connecting:
            return "Connecting…"
        case .failed:
            return buds.lastError ?? "Not connected"
        case .idle:
            return "Not connected"
        }
    }

    private var menu: some View {
        Menu {
            Button("Settings…") { openSettings() }.keyboardShortcut(",")
            Button("Reconnect") { buds.reconnect() }
                .disabled(buds.address == nil || buds.link == .connecting)
            Button("Use this Mac for audio") { buds.claimMacAudio() }
                .disabled(buds.link != .connected)
            Button("Try demo") { buds.connectDemo() }
                .disabled(buds.link == .connecting)
            if buds.link == .connected {
                Divider()
                Button("Forget this device", role: .destructive) { buds.forgetDevice() }
            }
            Divider()
            Button("Quit Buds Hub") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
                .circleGlass(interactive: true)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.quiet(.circle, hoverFill: false))
        .fixedSize()
        .help("Settings, reconnect and more")
        .accessibilityLabel("Menu")
    }

    // MARK: Noise control

    private var noiseControls: some View {
        VStack(spacing: 8) {
            noiseModeControl

            if buds.noiseMode == .anc, buds.has(.ancLevel) {
                ancLevelControl
                    .transition(.blurReplace)
            }

            if buds.noiseMode == .ambient, buds.has(.ambientVolume), buds.model?.ambientVolumeMax ?? 0 > 0 {
                ambientSlider
            }
        }
    }

    /// The icon-first segmented control is the product design: unselected
    /// modes stay icon-only, the selected mode expands to icon plus label, and
    /// the pill glides between them. A native `Picker` was prototyped and
    /// dropped because it lost that hierarchy and added an accent-filled
    /// segment that does not match the popover.
    private var noiseModeControl: some View {
        LiquidSegmented(items: buds.availableNoiseModes, selection: buds.noiseMode,
                        height: 28,
                        accessibilityGroupLabel: "Noise control",
                        onSelect: { mode in
                            guard mode != buds.noiseMode else { return }
                            buds.setNoiseMode(mode)
                        }) { mode, selected in
            HStack(spacing: 5) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .symbolEffect(.bounce, value: selected)
                if selected {
                    Text(mode.shortTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .help(mode.title)
            .accessibilityLabel(mode.title)
        } widthFor: { _, selected in selected ? nil : 42 }
    }

    private var ancLevelControl: some View {
        LiquidSegmented(items: LevelChoice.allCases,
                        selection: buds.ancLevelHigh ? .high : .low,
                        height: 20,
                        accessibilityGroupLabel: "Noise cancellation level",
                        onSelect: { choice in
                            let high = choice == .high
                            guard high != buds.ancLevelHigh else { return }
                            buds.setANCLevelHigh(high)
                        }, label: { choice, selected in
            Text(choice == .high ? "High" : "Low")
                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
        }, fitToLabels: true)
        .frame(height: 26)
    }

    private var ambientSlider: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.wave.1").font(.system(size: 12)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Slider(value: Binding(get: { Double(buds.ambientVolume) },
                                  set: { buds.setAmbientVolume(Int($0.rounded())) }),
                   in: 0...Double(max(1, buds.model?.ambientVolumeMax ?? 2)), step: 1)
                .controlSize(.mini)
                .tint(.accentColor)
                .accessibilityLabel("Ambient sound level")
            Image(systemName: "speaker.wave.3").font(.system(size: 12)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("\(buds.ambientVolume)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 16, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
    }

    // MARK: Battery

    private var batteries: some View {
        HStack(spacing: 0) {
            BatteryCell(side: "L", battery: buds.leftBattery, placement: buds.placementLeft,
                        symbol: leftEarbudSymbol)
            Spacer(minLength: 0)
            BatteryCell(side: "R", battery: buds.rightBattery, placement: buds.placementRight,
                        symbol: rightEarbudSymbol)
            if buds.has(.caseBattery) {
                Spacer(minLength: 0)
                BatteryCell(side: "Case", battery: buds.caseBattery, placement: nil,
                            symbol: Symbols.chargingCase)
            }
        }
        .frame(height: 24)
        .padding(.horizontal, 6)
    }

    /// `earbud.left` and `earbud.right` arrived with SF Symbols 2025
    /// (macOS 26). `Symbols` falls back to the shared earbuds glyph when the
    /// running system lacks them.
    private var leftEarbudSymbol: String { Symbols.earbudLeft }
    private var rightEarbudSymbol: String { Symbols.earbudRight }

    // MARK: Disconnected

    private var disconnected: some View {
        VStack(spacing: 8) {
            if buds.link == .connecting {
                VStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Opening the control channel…")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .insetSurface(cornerRadius: 14)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if let error = buds.lastError, buds.link != .idle {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if devices.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: Symbols.earbuds)
                                .font(.system(size: 26, weight: .light))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                            Text("Pair your Galaxy Buds in System Settings › Bluetooth, then come back here.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Open Bluetooth Settings") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.Bluetooth") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .buttonStyle(.glassProminent)
                            .controlSize(.small)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    } else {
                        HStack(spacing: 6) {
                            Menu {
                                ForEach(devices.indices, id: \.self) { index in
                                    Button {
                                        selectedAddress = devices[index].address
                                    } label: {
                                        Text(devices[index].name + (devices[index].model.map { " · \($0.displayName)" } ?? ""))
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(devices.first(where: { $0.address == selectedAddress })?.connected == true ? .green : .secondary)
                                        .frame(width: 6, height: 6)
                                    Text(devices.first(where: { $0.address == selectedAddress })?.name ?? "Choose device")
                                        .font(.callout)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold))
                                }
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.primary.opacity(0.07)))
                            }
                            .menuStyle(.button)
                            .menuIndicator(.hidden)
                            .buttonStyle(.plain)
                            Spacer(minLength: 0)
                            Button("Connect") {
                                guard selectedAddressIsValid else { return }
                                buds.connect(address: selectedAddress)
                            }
                            .buttonStyle(.glassProminent)
                            .controlSize(.small)
                            .disabled(!selectedAddressIsValid || buds.link == .connecting)
                        }
                    }
                    refreshButton
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .insetSurface(cornerRadius: 14)
            }

            HStack(spacing: 12) {
                Button("Try demo") { buds.connectDemo() }
                    .buttonStyle(.quiet)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if buds.address != nil {
                    Button("Retry") { buds.reconnect() }
                        .buttonStyle(.quiet)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var refreshButton: some View {
        Button {
            refreshDevices()
        } label: {
            Text("Refresh devices")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .buttonStyle(.quiet)
    }

    private func refreshDevices() {
        refreshGeneration += 1
        let generation = refreshGeneration
        DispatchQueue.global(qos: .userInitiated).async {
            let found = IOBluetoothTransport.discoverBudsDevices()
            DispatchQueue.main.async {
                guard generation == refreshGeneration else { return }
                devices = found
                let wanted = selectedAddress.isEmpty
                    ? (buds.address ?? SettingsStore.shared.lastAddress)
                    : selectedAddress
                if let wanted, found.contains(where: { $0.address == wanted }) {
                    selectedAddress = wanted
                } else {
                    selectedAddress = found.first?.address ?? ""
                }
            }
        }
    }

    private var selectedAddressIsValid: Bool {
        !selectedAddress.isEmpty && devices.contains { $0.address == selectedAddress }
    }

    private func openSettings() {
        SettingsWindow.open()
    }
}

private enum LevelChoice: Int, CaseIterable, Identifiable {
    case low, high
    var id: Int { rawValue }
}

private struct BatteryCell: View {
    let side: String
    let battery: BatteryLevel?
    let placement: Placement?
    let symbol: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(side).font(.system(size: 10, weight: .medium)).foregroundStyle(.tertiary)
            if battery?.charging == true {
                Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(.green)
            }
            Text(displayLevel)
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(color)
        }
        .help(placement?.title ?? side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sideName)
        .accessibilityValue(accessibilityLevel)
    }

    private var sideName: String {
        switch side {
        case "L": return "Left earbud battery"
        case "R": return "Right earbud battery"
        default: return "Case battery"
        }
    }

    private var accessibilityLevel: String {
        guard battery != nil, displayLevel != "—", let battery else { return "Unavailable" }
        return battery.charging ? "\(battery.level) percent, charging" : "\(battery.level) percent"
    }

    private var displayLevel: String {
        guard let battery else { return "—" }
        // The case reports 0 when it is not connected to the buds; don't scare
        // the user with a red "0%" in that state.
        if side == "Case", battery.level == 0, !battery.charging { return "—" }
        return "\(battery.level)%"
    }

    private var color: Color {
        guard let battery else { return .secondary }
        if battery.charging { return .green }
        if side == "Case", battery.level == 0 { return .secondary }
        return battery.level <= 20 ? .red : .primary
    }
}

private struct Collapsible<Content: View>: View {
    let expanded: Bool
    @ViewBuilder let content: () -> Content
    @StateObject private var size = MeasuredHeight()

    var body: some View {
        content()
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { size.height = $0 }
            .opacity(expanded ? 1 : 0)
            .frame(height: expanded ? size.height : 0, alignment: .top)
            .clipped()
            .allowsHitTesting(expanded)
            .accessibilityHidden(!expanded)
    }
}

private final class MeasuredHeight: ObservableObject {
    @Published var height: CGFloat = 0
}
