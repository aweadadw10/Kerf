import AppKit
import SwiftUI
import KerfCore
import KerfData

/// Centered, translucent input box for a free-form custom instruction
/// (⌃⌥⇧L). Same `NSPanel` plumbing as `ScenePanelController`:
///   - `nonactivatingPanel` so the user's frontmost app keeps logical focus
///     and `AXFocusedUIElement` stays pointed at their input field.
///   - Floats above normal windows; can become key (so the editor receives
///     typing + our Return/Esc interception) but never main.
///
/// At show time we snapshot the previous frontmost app + `AppContext`. On
/// submit we hide, re-activate that app (so the post-confirm AX read/write
/// targets the right field), then invoke `onSubmit(instruction, context)`.
@MainActor
public final class CustomInstructionPanelController {
    public struct Submission {
        public let instruction: String
        public let context: AppContext?
    }

    private var panel: NSPanel?
    private var onSubmit: ((Submission) -> Void)?
    private var capturedContext: AppContext?
    private var previousApp: NSRunningApplication?
    private var resignKeyObserver: NSObjectProtocol?

    public init() {}

    public func show(onSubmit: @escaping (Submission) -> Void) {
        // 1) Capture the user's frontmost app BEFORE the panel becomes key.
        let previousApp = NSWorkspace.shared.frontmostApplication
        let ctx = AppContext.current()
        self.previousApp = previousApp
        self.capturedContext = ctx
        self.onSubmit = onSubmit

        // 2) Build fresh content each show so state never leaks between uses.
        let panel = panel ?? makePanel()
        panel.contentView = NSHostingView(rootView: CustomInstructionPanelView(
            onSubmit: { [weak self] instruction in self?.commitSubmit(instruction) },
            onCancel: { [weak self] in self?.commitCancel() }
        ))
        positionInActiveScreen(panel)

        // Activate Kerf so the input method / Dictation routes typed and
        // **voice** input into our editor. Without this, the panel can hold
        // the keyboard first-responder while the previous app stays the
        // system's *active* app — and Dictation follows the active app, so
        // spoken text lands back in the original field (e.g. WeChat) instead
        // of here. We restore the previous app on submit/cancel.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        installResignKeyDismissal(on: panel)
        focusEditor(in: panel)
    }

    /// Put the keyboard caret in the editor as soon as the panel is key, so
    /// the user can type immediately without a second click. The NSTextView
    /// lives deep inside the SwiftUI/NSHostingView tree, so we search for it
    /// and retry on a short tick until both the window is key and the hosting
    /// view has finished building its NSView subtree.
    private func focusEditor(in panel: NSPanel, attempt: Int = 0) {
        guard attempt < 12 else { return }
        if panel.isKeyWindow, let textView = Self.firstTextView(in: panel.contentView) {
            panel.makeFirstResponder(textView)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(16)) { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.focusEditor(in: panel, attempt: attempt + 1)
        }
    }

    private static func firstTextView(in view: NSView?) -> NSTextView? {
        guard let view else { return nil }
        if let textView = view as? NSTextView { return textView }
        for subview in view.subviews {
            if let found = firstTextView(in: subview) { return found }
        }
        return nil
    }

    public func hide() {
        panel?.orderOut(nil)
        removeResignKeyObserver()
        // Drop the content view so the editor (and its first-responder /
        // text state) is torn down; next show rebuilds from scratch.
        panel?.contentView = nil
    }

    /// Dismiss when the user clicks outside the panel (another window becomes
    /// key, so we resign). Re-installed every show so a stale observer never
    /// lingers.
    private func installResignKeyDismissal(on panel: NSPanel) {
        removeResignKeyObserver()
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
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

    /// Esc / outside-dismiss path. Hide and hand activation back to the app
    /// the user came from, so they're not left staring at a deactivated
    /// field (we stole activation to show the panel).
    private func commitCancel() {
        let previous = previousApp
        hide()
        previous?.activate(options: [.activateIgnoringOtherApps])
    }

    private func commitSubmit(_ instruction: String) {
        let ctx = capturedContext
        let previous = previousApp
        let onSubmit = self.onSubmit

        hide()

        // Re-activate the previously frontmost app so the Coordinator's
        // post-confirm AX read/write targets its input field, not Kerf.
        previous?.activate(options: [.activateIgnoringOtherApps])

        // Give macOS a tick to switch focus before the read happens inside
        // the Coordinator. 50ms matches ScenePanelController.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            onSubmit?(Submission(instruction: instruction, context: ctx))
        }
    }

    private func makePanel() -> NSPanel {
        // NOTE: intentionally NOT `.nonactivatingPanel`. This panel takes text
        // (incl. voice) input, which the input-method/Dictation subsystem
        // routes to the *active* app. We activate Kerf on show so input lands
        // here, then restore the previous app on submit/cancel.
        let p = InputPanel(
            contentRect: NSRect(x: 0, y: 0, width: 524, height: 220),
            styleMask: [.borderless, .fullSizeContentView],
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

    /// Center on the screen containing the mouse pointer (the one the user is
    /// actually looking at on multi-monitor setups).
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

/// Borderless `NSPanel` that may become key/main so the editor can receive
/// keyboard *and* input-method/Dictation input once Kerf is activated.
private final class InputPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
