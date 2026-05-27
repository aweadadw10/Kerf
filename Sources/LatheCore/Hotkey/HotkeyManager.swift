import Foundation
import KeyboardShortcuts

/// Two named global shortcuts that map to Lathe's core actions.
///
/// We piggyback on sindresorhus/KeyboardShortcuts which uses Carbon
/// `RegisterEventHotKey` under the hood — same primitive as macOS's
/// own keyboard-shortcut subsystem. Defaults are chosen to avoid the
/// most common app-level shortcuts.
public extension KeyboardShortcuts.Name {
    /// Silent optimize: read current input → AI polish → replace.
    static let silentOptimize = Self("silentOptimize", default: .init(.k, modifiers: [.control, .option, .shift]))

    /// Scene panel: show centered translucent picker.
    static let scenePanel = Self("scenePanel", default: .init(.j, modifiers: [.control, .option, .shift]))
}

/// Registers global hotkey listeners and forwards events to the Coordinator.
public final class HotkeyManager {
    public init() {}

    /// Begin listening. Call once at app launch after AX permission is granted
    /// (otherwise modifier-only shortcuts won't receive events).
    public func start(
        onOptimize: @escaping @Sendable () -> Void,
        onScenePanel: @escaping @Sendable () -> Void
    ) {
        KeyboardShortcuts.onKeyDown(for: .silentOptimize, action: onOptimize)
        KeyboardShortcuts.onKeyDown(for: .scenePanel, action: onScenePanel)
    }

    /// Stop all listeners. Used when the user pauses Lathe from the menu bar.
    public func stop() {
        KeyboardShortcuts.removeAllHandlers()
    }
}
