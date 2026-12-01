import AppKit
import SwiftUI

/// Owns the Settings window. An accessory app without a menu bar cannot rely on
/// the SwiftUI `Settings` scene: the private `showSettingsWindow:` action finds
/// no responder once `MenuBarExtra` is gone, so the window never appears.
@MainActor
enum SettingsWindow {
    /// Set by `StatusItemController` so opening Settings can dismiss the
    /// popover before the window takes focus.
    static weak var popover: StatusItemController?
    private static var window: NSWindow?

    static func open() {
        popover?.close()
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private static func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: SettingsView(model: AppModel.shared))
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.title = "Buds Hub Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.setFrameAutosaveName("BudsHubSettings")
        if !window.setFrameUsingName("BudsHubSettings") { window.center() }
        return window
    }
}
