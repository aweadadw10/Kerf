import AppKit
import KeyboardShortcuts
import KerfData

/// Owns the menu-bar `NSStatusItem`. Kerf is an accessory app (no Dock icon),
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
    private var openOnboardingHandler: (() -> Void)?
    private var checkForUpdatesHandler: (() -> Void)?

    /// Read-only menu rows that show the user's current bindings.
    /// We don't use `NSMenuItem.setShortcut(for:)` (which the library
    /// provides) because that wires the binding into `keyEquivalent` —
    /// macOS then intercepts the keystroke while the menu is open,
    /// buffering the global hotkey until the menu closes. Showing the
    /// glyphs inline as part of the title text avoids that interception
    /// and is also more obvious to users (a real shortcut on a menu item
    /// reads as "click this item to run", not "informational").
    private var silentOptimizeShortcutItem: NSMenuItem?
    private var scenePanelShortcutItem: NSMenuItem?
    private var customInstructionShortcutItem: NSMenuItem?
    private var shortcutObserver: NSObjectProtocol?
    // We don't bother removing the observer on deinit — MenuBarController
    // is owned by AppDelegate for the app's whole lifetime, and the
    // [weak self] capture in the observer block keeps the reference
    // graph clean.

    /// Whether hotkeys are currently silenced. Drives the menu item label
    /// ("暂停 Kerf" vs "恢复 Kerf") and the menu bar icon variant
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
        togglePause: @escaping () -> Void,
        openOnboarding: @escaping () -> Void,
        checkForUpdates: @escaping () -> Void
    ) {
        self.openSettingsHandler = openSettings
        self.togglePauseHandler = togglePause
        self.openOnboardingHandler = openOnboarding
        self.checkForUpdatesHandler = checkForUpdates

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureButton(item.button)

        let menu = NSMenu()

        // Read-only "current bindings" group. `isEnabled = false` makes
        // the rows look like passive informational text (dimmed) and
        // makes them un-clickable.
        let optimizeRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        optimizeRow.isEnabled = false
        menu.addItem(optimizeRow)
        self.silentOptimizeShortcutItem = optimizeRow

        let sceneRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        sceneRow.isEnabled = false
        menu.addItem(sceneRow)
        self.scenePanelShortcutItem = sceneRow

        let customRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        customRow.isEnabled = false
        menu.addItem(customRow)
        self.customInstructionShortcutItem = customRow

        refreshShortcutLabels()
        installShortcutChangeObserver()

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: L10n.t("menu.preferences"),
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

        let onboardingItem = NSMenuItem(title: L10n.t("menu.onboarding"),
                                        action: #selector(triggerOpenOnboarding),
                                        keyEquivalent: "")
        onboardingItem.target = self
        menu.addItem(onboardingItem)

        let updatesItem = NSMenuItem(title: L10n.t("menu.checkForUpdates"),
                                     action: #selector(triggerCheckForUpdates),
                                     keyEquivalent: "")
        updatesItem.target = self
        menu.addItem(updatesItem)

        let aboutItem = NSMenuItem(title: L10n.t("menu.about"),
                                   action: #selector(showAbout),
                                   keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        menu.addItem(withTitle: L10n.t("menu.quit"),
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

    // MARK: - Shortcut display

    /// Format the two shortcut rows with the current bindings. Called on
    /// install + whenever the `shortcutByNameDidChange` notification
    /// fires (i.e. the user picks a new shortcut in Settings → 快捷键).
    private func refreshShortcutLabels() {
        silentOptimizeShortcutItem?.title = formatShortcutRow(
            label: L10n.t("menu.shortcut.silentOptimize"),
            name: .silentOptimize
        )
        scenePanelShortcutItem?.title = formatShortcutRow(
            label: L10n.t("menu.shortcut.scenePanel"),
            name: .scenePanel
        )
        customInstructionShortcutItem?.title = formatShortcutRow(
            label: L10n.t("menu.shortcut.customInstruction"),
            name: .customInstruction
        )
    }

    private func formatShortcutRow(label: String, name: KeyboardShortcuts.Name) -> String {
        let glyphs: String = {
            if let shortcut = KeyboardShortcuts.getShortcut(for: name) {
                return shortcut.description
            }
            return L10n.t("menu.shortcut.unbound")
        }()
        // Two leading spaces give the row a little breathing room from
        // the menu's left edge so it doesn't read as "this is clickable".
        return "  \(label)    \(glyphs)"
    }

    private func installShortcutChangeObserver() {
        guard shortcutObserver == nil else { return }
        // The library posts this notification when the user records a
        // new shortcut, but the symbol itself is `internal` and not
        // re-exported. Re-declaring the same raw string here matches by
        // value (Notification.Name is a transparent string wrapper).
        let name = Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")
        shortcutObserver = NotificationCenter.default.addObserver(
            forName: name,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshShortcutLabels()
            }
        }
    }

    // MARK: - Actions

    @objc private func triggerOpenSettings() {
        openSettingsHandler?()
    }

    @objc private func triggerTogglePause() {
        togglePauseHandler?()
    }

    @objc private func triggerOpenOnboarding() {
        openOnboardingHandler?()
    }

    @objc private func triggerCheckForUpdates() {
        checkForUpdatesHandler?()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    // MARK: - Chrome

    private var pauseTitle: String {
        L10n.t(paused ? "menu.resume" : "menu.pause")
    }

    private func refreshChrome() {
        pauseMenuItem?.title = pauseTitle
        configureButton(statusItem?.button)
    }

    /// Status-bar button glyph. When active, prefer the bundled Kerf mark
    /// (`Resources/kerf-menubar.png`) as a template image so macOS handles
    /// the light/dark tinting natively. When paused, use the SF Symbol
    /// `pause.circle.fill` to communicate the disabled state unmistakably.
    /// Falls back to SF Symbol `sparkles` if the bundled asset is missing.
    private func configureButton(_ button: NSStatusBarButton?) {
        guard let button else { return }
        button.title = ""

        if paused {
            if let image = NSImage(systemSymbolName: "pause.circle.fill",
                                    accessibilityDescription: "Kerf 已暂停") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "⏸"
            }
            return
        }

        if let image = KerfResources.image(named: "kerf-menubar") {
            image.isTemplate = true
            image.size = NSSize(width: 18, height: 18)
            button.image = image
            return
        }

        if let image = NSImage(systemSymbolName: "sparkles",
                                accessibilityDescription: "Kerf") {
            image.isTemplate = true
            button.image = image
        } else {
            button.title = "K"
        }
    }
}
