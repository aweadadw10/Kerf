import AppKit
import SwiftUI
import KerfData

/// Hosts `SettingsView` inside a plain `NSWindow`.
///
/// SwiftUI's `Settings { ... }` scene + `showSettingsWindow:` selector path
/// **does not work** in accessory-policy menu-bar apps — the selector finds no
/// responder in the chain (no key window, no app menu installed by SwiftUI),
/// so `NSApp.sendAction` returns false and nothing happens. We bypass it by
/// owning the window ourselves via `NSHostingController`.
@MainActor
public final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let prefs: AppPreferences

    public init(prefs: AppPreferences) {
        self.prefs = prefs
        super.init()
    }

    public func show() {
        if let window = window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(
            rootView: SettingsView().environmentObject(prefs)
        )
        let window = NSWindow(contentViewController: hosting)
        window.title = "Kerf — \(L10n.t("settings.window.title"))"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.minSize = NSSize(width: 720, height: 480)
        window.setContentSize(NSSize(width: 820, height: 560))
        window.center()
        window.isReleasedWhenClosed = false   // keep instance alive between opens
        window.delegate = self
        // Activate as a regular window so it can take focus & receive events.
        window.collectionBehavior = [.fullScreenAuxiliary]

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - NSWindowDelegate

    public func windowWillClose(_ notification: Notification) {
        // We keep the window object so re-opening is instant; just let it
        // disappear. No teardown needed.
    }
}
