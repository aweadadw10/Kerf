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

    public override init() {
        super.init()
    }

    public func install(openSettings: @escaping () -> Void) {
        self.openSettingsHandler = openSettings

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "L"
        // TODO Week 8: ship a proper SF Symbol / template icon

        let menu = NSMenu()
        let settingsItem = NSMenuItem(title: "偏好设置…",
                                      action: #selector(triggerOpenSettings),
                                      keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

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

    @objc private func triggerOpenSettings() {
        openSettingsHandler?()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }
}
