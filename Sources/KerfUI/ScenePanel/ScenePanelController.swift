import AppKit
import SwiftUI
import KerfCore
import KerfData

/// Centered, translucent, Raycast-style scene picker. Backed by a custom
/// `NSPanel` configured to:
///   - **Not** activate the app on show (`nonactivatingPanel` style mask),
///     so the original frontmost app keeps its focus and `AXFocusedUIElement`
///     stays pointed at the user's input field.
///   - Float above all normal windows (`level = .floating + 1`).
///   - Become key only on demand so we can intercept arrow / Enter / Esc / 1–9.
///
/// At show time we snapshot the **previous frontmost** `NSRunningApplication`
/// + `AppContext`. On pick:
///   1. Hide the panel.
///   2. Re-activate the previous app (defensive — even if the panel didn't
///      activate us, this guarantees AX targets the right window).
///   3. Invoke the caller's `onPick(scene, context)`.
@MainActor
public final class ScenePanelController {
    public struct Selection {
        public let scene: KerfData.Scene
        public let context: AppContext?
    }

    private var panel: NSPanel?
    private var onPick: ((Selection) -> Void)?
    private var onOpenSettings: (() -> Void)?
    private var scenes: [KerfData.Scene] = []
    private var capturedContext: AppContext?
    private var previousApp: NSRunningApplication?
    private var resignKeyObserver: NSObjectProtocol?

    public init() {}

    public func show(
        scenes: [KerfData.Scene],
        onOpenSettings: @escaping () -> Void,
        onPick: @escaping (Selection) -> Void
    ) {
        // 1) Capture the user's frontmost app BEFORE the panel does anything.
        //    `frontmostApplication` is the most-recently-activated app; even
        //    with a nonactivating panel, Kerf should not show up here.
        let previousApp = NSWorkspace.shared.frontmostApplication
        let ctx = AppContext.current()
        self.previousApp = previousApp
        self.capturedContext = ctx
        self.scenes = scenes
        self.onPick = onPick
        self.onOpenSettings = onOpenSettings

        // 2) Build / refresh panel content. Content view is rebuilt every show
        //    so scenes edits from Settings land immediately.
        let panel = panel ?? makePanel()
        panel.contentView = NSHostingView(rootView: ScenePanelView(
            scenes: scenes,
            onPick: { [weak self] picked in self?.commitPick(picked) },
            onCancel: { [weak self] in self?.hide() },
            onOpenSettings: { [weak self] in self?.commitOpenSettings() }
        ))
        positionInActiveScreen(panel)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        installResignKeyDismissal(on: panel)
    }

    public func hide() {
        panel?.orderOut(nil)
        removeResignKeyObserver()
        // Don't release; reuse on next show for instant pop.
    }

    /// Dismiss when the user clicks outside the panel (any other window
    /// becomes key, so we resign). Re-installed every show so a stale
    /// observer never lingers.
    private func installResignKeyDismissal(on panel: NSPanel) {
        removeResignKeyObserver()
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            // Already on main; hop into MainActor to talk to our @MainActor methods.
            Task { @MainActor in
                self?.hide()
            }
        }
    }

    private func removeResignKeyObserver() {
        if let observer = resignKeyObserver {
            NotificationCenter.default.removeObserver(observer)
            resignKeyObserver = nil
        }
    }

    /// Gear-button path. Closes the scene picker immediately so it's not
    /// stacked behind the Settings window, then asks the caller to bring
    /// up Settings. The caller's handler typically does
    /// `NSApp.activate(...) + makeKeyAndOrderFront(...)`; we don't need
    /// the previous-app reactivation dance that `commitPick` does because
    /// the user is choosing to switch context to Settings, not return to
    /// their original input field.
    private func commitOpenSettings() {
        let handler = self.onOpenSettings
        hide()
        handler?()
    }

    private func commitPick(_ scene: KerfData.Scene) {
        let ctx = capturedContext
        let previous = previousApp
        let onPick = self.onPick

        hide()

        // Defensive: re-activate the previously frontmost app so AX targets
        // its input field rather than (god forbid) Kerf.
        previous?.activate(options: [.activateIgnoringOtherApps])

        // Give macOS a tick to switch focus before AX read happens inside
        // Coordinator. 50ms is generous enough in practice.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            onPick?(Selection(scene: scene, context: ctx))
        }
    }

    private func makePanel() -> NSPanel {
        // 520pt visible card + 2pt slack (no shadow now). Height fits the
        // tallest scene list comfortably.
        let p = NonactivatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 524, height: 404),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false       // SwiftUI draws the depth shadow
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)) + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.hidesOnDeactivate = false
        return p
    }

    /// Center the panel on the screen containing the mouse pointer (rather
    /// than `NSScreen.main`, which on multi-monitor setups is usually the
    /// screen with the menu bar, not the one the user is looking at).
    private func positionInActiveScreen(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
        let frame = window.frame
        let target = NSRect(
            x: screen.frame.midX - frame.width / 2,
            y: screen.frame.midY - frame.height / 2,
            width: frame.width,
            height: frame.height
        )
        window.setFrame(target, display: true)
    }
}

/// `NSPanel` subclass that may become key (so we receive keyboard events)
/// without ever becoming main (so the host app doesn't surface us as a
/// document window).
private final class NonactivatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
