import Foundation
import os

/// File-backed persistence for `HistoryEntry`. Writes go through an
/// `OSAllocatedUnfairLock` so concurrent `append` calls from multiple flows
/// can't trample each other; reads use the same lock so observers see a
/// consistent snapshot.
///
/// Storage lives at `~/Library/Application Support/com.kerf.app/history.json`
/// — outside UserDefaults so the prefs plist stays small and survives
/// independently if the user nukes prefs to "reset" Kerf.
public final class HistoryStore: @unchecked Sendable {

    public static let shared = HistoryStore()

    /// Newest-first. Cap is enforced on every append; the older tail is
    /// dropped silently. 500 was picked to be comfortably above a few
    /// weeks of heavy use without ballooning the JSON file.
    public static let maxEntries: Int = 500

    private let url: URL
    private let lock = OSAllocatedUnfairLock<[HistoryEntry]>(initialState: [])

    /// Init with the production path. Tests can inject a temp `url` to
    /// avoid touching the user's real Application Support directory.
    public init(url: URL = HistoryStore.defaultURL()) {
        self.url = url
        loadFromDisk()
    }

    /// Default storage path. Creates the parent directory if missing so
    /// callers don't have to handle `ENOENT` on first run.
    public static func defaultURL() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("com.kerf.app", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    // MARK: - Read

    /// Snapshot of all entries, newest first.
    public func all() -> [HistoryEntry] {
        lock.withLock { $0 }
    }

    // MARK: - Write

    /// Prepend `entry` and trim to `maxEntries`. Persists immediately.
    public func append(_ entry: HistoryEntry) {
        let updated: [HistoryEntry] = lock.withLock { state in
            state.insert(entry, at: 0)
            if state.count > Self.maxEntries {
                state = Array(state.prefix(Self.maxEntries))
            }
            return state
        }
        persist(updated)
    }

    public func remove(id: UUID) {
        let updated: [HistoryEntry] = lock.withLock { state in
            state.removeAll { $0.id == id }
            return state
        }
        persist(updated)
    }

    public func clearAll() {
        lock.withLock { $0 = [] }
        persist([])
    }

    // MARK: - Disk I/O

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: url) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([HistoryEntry].self, from: data) else { return }
        lock.withLock { $0 = decoded }
    }

    private func persist(_ entries: [HistoryEntry]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(entries) else { return }
        // Write atomically so a crash mid-write doesn't corrupt the file.
        try? data.write(to: url, options: .atomic)
    }
}
