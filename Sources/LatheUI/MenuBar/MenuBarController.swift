import AppKit

/// Owns the menu-bar `NSStatusItem`. Lathe is an accessory app (no Dock icon),
/// so this is the user's primary entry point to Settings / pause / quit.
///
/// Actions are wired via closures supplied by the caller — keeps this class
/// platform-agnostic and lets AppDelegate own the actual lifecycle objects
/// (`SettingsWindowController`, `HotkeyManager`, etc.).
@MainActor
public final class MenuBarController: NSObject {
    private var statusItem: NSStatusItem?
    private var openSettingsHandler: (() -> Void)?
    private var togglePauseHandler: (() -> Void)?

    /// Whether hotkeys are currently silenced. Drives the menu item label
    /// ("暂停 Lathe" vs "恢复 Lathe") and the menu bar icon variant
    /// (`pause.fill` vs the normal sparkles glyph).
    private var paused: Bool = false {
        didSet { refreshChrome() }
    }

    /// Keep references so we can mutate label / state on toggle.
    private var pauseMenuItem: NSMenuItem?

    public override init() {
        super.init()
    }

    public func install(
        openSettings: @escaping () -> Void,
        togglePause: @escaping () -> Void
    ) {
        self.openSettingsHandler = openSettings
        self.togglePauseHandler = togglePause

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureButton(item.button)

        let menu = NSMenu()

        let settingsItem = NSMenuItem(title: "偏好设置…",
                                      action: #selector(triggerOpenSettings),
                                      keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let pauseItem = NSMenuItem(title: pauseTitle,
                                   action: #selector(triggerTogglePause),
                                   keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)
        self.pauseMenuItem = pauseItem

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(title: "关于 Lathe",
                                   action: #selector(showAbout),
                                   keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        menu.addItem(withTitle: "退出",
                     action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")

        item.menu = menu
        statusItem = item
    }

    /// External setter — AppDelegate calls this after toggling so the menu
    /// title / icon reflect reality even if state changed by another path.
    public func setPaused(_ value: Bool) {
        paused = value
    }

    // MARK: - Actions

    @objc private func triggerOpenSettings() {
        openSettingsHandler?()
    }

    @objc private func triggerTogglePause() {
        togglePauseHandler?()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    // MARK: - Chrome

    private var pauseTitle: String {
        paused ? "恢复 Lathe" : "暂停 Lathe"
    }

    private func refreshChrome() {
        pauseMenuItem?.title = pauseTitle
        configureButton(statusItem?.button)
    }

    /// Status-bar button glyph: SF Symbol that switches between active /
    /// paused. Marked as a template image so macOS handles the
    /// light/dark menu bar tinting.
    private func configureButton(_ button: NSStatusBarButton?) {
        guard let button else { return }
        button.title = ""
        let name = paused ? "pause.circle.fill" : "sparkles"
        if let image = NSImage(systemSymbolName: name, accessibilityDescription: "Lathe") {
            image.isTemplate = true
            button.image = image
        } else {
            button.title = paused ? "⏸" : "L"
        }
    }
}
