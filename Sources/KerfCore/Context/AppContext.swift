import AppKit

/// Snapshot of the frontmost application at the moment a hotkey fires.
///
/// Mirrors OpenLess `selection.rs::current_front_app` but using
/// `NSWorkspace.shared.frontmostApplication` directly.
public struct AppContext: Sendable, Equatable {
    public let bundleID: String
    public let displayName: String

    public init(bundleID: String, displayName: String) {
        self.bundleID = bundleID
        self.displayName = displayName
    }

    /// Capture the current frontmost app. Returns nil only if no app is
    /// frontmost (rare — usually only during early launch / login window).
    public static func current() -> AppContext? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let bundle = app.bundleIdentifier ?? "unknown"
        let name = app.localizedName ?? bundle
        return AppContext(bundleID: bundle, displayName: name)
    }
}
