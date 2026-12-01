import AppKit
import SwiftUI
import BudsKit

// MARK: - Glass / material helpers (macOS 14+ with macOS 26 Liquid Glass when available)

struct GlassBox<Content: View>: View {
    var spacing: CGFloat = 0
    @ViewBuilder var content: () -> Content

    @ViewBuilder var body: some View {
        if #available(macOS 26.0, *) {
            SwiftUICore.GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

struct AdaptiveGlassButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        if #available(macOS 26.0, *) {
            Button(configuration).buttonStyle(SwiftUI.GlassButtonStyle())
        } else {
            Button(configuration).buttonStyle(.bordered)
        }
    }
}

struct AdaptiveGlassProminentButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        if #available(macOS 26.0, *) {
            Button(configuration).buttonStyle(SwiftUI.GlassProminentButtonStyle())
        } else {
            Button(configuration).buttonStyle(.borderedProminent)
        }
    }
}

extension PrimitiveButtonStyle where Self == AdaptiveGlassButtonStyle {
    static var glass: AdaptiveGlassButtonStyle { AdaptiveGlassButtonStyle() }
}

extension PrimitiveButtonStyle where Self == AdaptiveGlassProminentButtonStyle {
    static var glassProminent: AdaptiveGlassProminentButtonStyle { AdaptiveGlassProminentButtonStyle() }
}

extension View {
    @ViewBuilder
    func circleGlass(interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .circle)
            } else {
                self.glassEffect(.regular, in: .circle)
            }
        } else {
            self
                .background(Circle().fill(Color.primary.opacity(0.08)))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func tintedCircleGlass(_ tint: Color?) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.tint(tint ?? .clear), in: .circle)
        } else {
            self
                .background(Circle().fill(tint ?? Color.secondary.opacity(0.15)))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func capsuleGlass() -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        }
    }

    /// A quiet, translucent surface for grouped content inside the popover.
    /// It uses a system material instead of a second `glassEffect` layer so
    /// the popover's glass stays visible and the content remains legible.
    func insetSurface(cornerRadius: CGFloat = 12) -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
    }
}

// MARK: - Symbols

/// SF Symbol names that may be missing on older systems resolve to the first
/// one the running OS can actually draw.
enum Symbols {
    static func pick(_ names: String...) -> String {
        for name in names where NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
            return name
        }
        return names.last ?? "questionmark"
    }

    static let earbuds = pick("earbuds", "headphones")
    static let earbudLeft = pick("earbud.left", "earbuds", "headphones")
    static let earbudRight = pick("earbud.right", "earbuds", "headphones")
    static let chargingCase = pick("airpods.chargingcase", "earbuds.case", "battery.100")
}

// MARK: - Interactive feedback

/// Button style for custom (non-glass) controls: hover and pressed feedback,
/// a visible keyboard focus ring, and dimming when disabled.
struct QuietButtonStyle: ButtonStyle {
    enum Shape { case capsule, circle, rounded(CGFloat) }
    var shape: Shape = .capsule
    /// Off for controls that already draw their own hover state (glass).
    var hoverFill = true

    func makeBody(configuration: Configuration) -> some View {
        QuietButtonBody(configuration: configuration, shape: shape, hoverFill: hoverFill)
    }

    private struct QuietButtonBody: View {
        let configuration: Configuration
        let shape: Shape
        let hoverFill: Bool
        @State private var hovered = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        private var anyShape: AnyShape {
            switch shape {
            case .capsule: return AnyShape(Capsule())
            case .circle: return AnyShape(Circle())
            case .rounded(let radius): return AnyShape(RoundedRectangle(cornerRadius: radius))
            }
        }

        var body: some View {
            configuration.label
                .background {
                    if hoverFill {
                        anyShape.fill(Color.primary.opacity(configuration.isPressed ? 0.10 : (hovered ? 0.06 : 0)))
                    }
                }
                .overlay {
                    if isFocused {
                        anyShape.stroke(Color.accentColor.opacity(0.8), lineWidth: 2)
                    }
                }
                .contentShape(anyShape)
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { hovered = isEnabled && $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        }
    }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var quiet: QuietButtonStyle { QuietButtonStyle() }
    static func quiet(_ shape: QuietButtonStyle.Shape, hoverFill: Bool = true) -> QuietButtonStyle {
        QuietButtonStyle(shape: shape, hoverFill: hoverFill)
    }
}

// MARK: - Cards and rows

struct Card<Content: View>: View {
    var title: String?
    var symbol: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(spacing: 6) {
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                            .accessibilityHidden(true)
                    }
                    Text(title).font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    let symbol: String
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .opacity(isEnabled ? 1 : 0.55)
            Spacer(minLength: 6)
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .accessibilityLabel(title)
        }
        .frame(minHeight: 30)
    }
}

struct MenuRow: View {
    let title: String
    let value: String
    let options: [String]
    let onSelect: (Int) -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.body)
                .lineLimit(2)
                .layoutPriority(1)
                .opacity(isEnabled ? 1 : 0.55)
            Spacer(minLength: 6)
            Menu {
                ForEach(options.indices, id: \.self) { index in
                    Button(options[index]) { onSelect(index) }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(value).font(.body.weight(.medium)).lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 130, alignment: .trailing)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
                .contentShape(Capsule())
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.quiet(.capsule, hoverFill: false))
            .fixedSize()
            .accessibilityLabel(title)
            .accessibilityValue(value)
        }
        .frame(minHeight: 30)
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String
    var mono = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? .body.monospaced() : .body)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .frame(minHeight: 22)
    }
}

// MARK: - Mode presentation (UI only)

extension NoiseMode {
    var symbol: String {
        switch self {
        case .off: return "speaker.slash"
        case .anc: return "waveform.path.ecg"
        case .ambient: return "ear"
        case .adaptive: return "wand.and.stars"
        }
    }
}

extension Placement {
    var title: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .wearing: return "In ear"
        case .idle: return "Out of ear"
        case .inCase: return "In case"
        case .closedCase: return "Case closed"
        case .charging: return "Charging"
        }
    }
}
