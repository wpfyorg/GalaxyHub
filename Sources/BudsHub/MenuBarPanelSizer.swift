import AppKit

/// The popover content reports its measured height here. The status item
/// controller owns the panel and resizes it with the top edge pinned under the
/// menu bar, so collapsing "More" does not leave dead space behind.
@MainActor
enum MenuBarPanelSizer {
    static let contentWidth: CGFloat = 300
    /// Tallest the panel may be on the current screen. The controller refreshes
    /// it each time the panel opens or resizes; taller content scrolls.
    static var maxHeight: CGFloat = .greatestFiniteMagnitude
    /// Last measured natural content height, used to open at the right size.
    private(set) static var lastHeight: CGFloat = 0
    static var onHeightChange: ((CGFloat) -> Void)?

    static func syncHeight(_ height: CGFloat) {
        guard height.isFinite, height > 0 else { return }
        lastHeight = height
        onHeightChange?(height)
    }
}
