import AppKit
import SwiftUI
import KerfData

/// Hosts `OnboardingView` in a plain `NSWindow`. Same pattern as
/// `SettingsWindowController` — SwiftUI's window-scene path doesn't play
/// well with `.accessory` activation policy.
///
/// The controller persists the "hasOnboarded" flag when the user finishes
/// the wizard so the window never reappears on subsequent launches.
@MainActor
public final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let prefs: AppPreferences
    private let store: PreferencesStore

    public init(prefs: AppPreferences, store: PreferencesStore = .shared) {
        self.prefs = prefs
        self.store = store
        super.init()
    }

    /// Show the wizard. If the user has already onboarded this is a no-op
    /// when `force` is false — callers can override with `force: true` to
    /// re-run the wizard (e.g. from a menu-bar item we might add later).
    public func showIfNeeded(force: Bool = false) {
        if !force && store.bool(forKey: PreferencesStore.Keys.hasOnboarded, default: false) {
            return
        }
        show()
    }

    public func show() {
        if let window = window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        // The view's `onFinish` flips the persisted flag + dismisses.
        // Capture the controller weakly so SwiftUI's view graph doesn't
        // strongly retain us beyond the window lifetime.
        let view = OnboardingView { [weak self] in
            self?.finish()
        }
        .environmentObject(prefs)

        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Kerf"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 560, height: 460)
        window.setContentSize(NSSize(width: 560, height: 460))
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = [.fullScreenAuxiliary]

        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        store.setBool(true, forKey: PreferencesStore.Keys.hasOnboarded)
        window?.close()
    }

    // MARK: - NSWindowDelegate

    public func windowWillClose(_ notification: Notification) {
        // If the user closes the window via the red traffic light *without*
        // completing the wizard, treat that as "skipped" — flip the flag
        // anyway so we don't pester them on every launch. They can revisit
        // any settings via menu bar → 偏好设置.
        if !store.bool(forKey: PreferencesStore.Keys.hasOnboarded, default: false) {
            store.setBool(true, forKey: PreferencesStore.Keys.hasOnboarded)
        }
    }
}
