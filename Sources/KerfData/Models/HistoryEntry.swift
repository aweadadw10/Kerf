import Foundation

/// A single completed polish operation. Persisted to disk so users can
/// review what they polished after the fact (Cmd+Z is per-app and doesn't
/// remember anything once the source app dies; Kerf keeps its own ledger).
///
/// **Storage location**: `~/Library/Application Support/com.kerf.app/history.json`
/// (see `HistoryStore`). UserDefaults would also work for v0.1 but history
/// can grow into the hundreds of KB quickly with long documents, and that
/// bloats the prefs plist — better to keep it in its own file.
///
/// **Cap**: `HistoryStore` keeps the newest 500 entries; older ones are
/// dropped on append. 500 covers a few weeks of active use without
/// turning the file into a multi-MB blob.
public struct HistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let originalText: String
    public let polishedText: String

    /// The scene the user picked (or the default scene if they used the
    /// silent ⌃⌥⇧K hotkey). Stored as a display name string rather than a
    /// scene ID because the user may delete/rename the scene later and we
    /// still want the history row to read sensibly.
    public let sceneName: String

    /// Best-effort identification of the source app at polish time. May be
    /// empty if `AppContext.current()` couldn't resolve the frontmost
    /// process (rare but possible during space-switches).
    public let appBundleID: String
    public let appDisplayName: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        originalText: String,
        polishedText: String,
        sceneName: String,
        appBundleID: String,
        appDisplayName: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.originalText = originalText
        self.polishedText = polishedText
        self.sceneName = sceneName
        self.appBundleID = appBundleID
        self.appDisplayName = appDisplayName
    }
}
