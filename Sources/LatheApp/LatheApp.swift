import SwiftUI
import LatheUI

/// SwiftUI app entry. The Settings window is **not** declared as a SwiftUI
/// `Settings { ... }` scene because that scene's `showSettingsWindow:`
/// selector isn't wired up in accessory-policy menu-bar apps. We host
/// `SettingsView` inside a plain `NSWindow` (see `SettingsWindowController`)
/// and the menu bar opens it directly.
///
/// SwiftUI still requires the App to declare at least one Scene; we use a
/// `Settings { EmptyView() }` placeholder that never becomes visible.
@main
struct LatheApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}
