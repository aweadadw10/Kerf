import AppKit
import Foundation

/// Coordinates the "borrow → restore" lifecycle of the system clipboard when
/// we use Cmd+V to write text into a foreign application.
///
/// Replicates the state machine from OpenLess `insertion.rs`:
///   - Every restore request gets a monotonically increasing `restoreID`.
///   - Concurrent triggers share the **earliest** captured original — never
///     overwrite it with what a later trigger sees (otherwise rapid
///     double-firing of the hotkey would corrupt the user's clipboard).
///   - Restore runs after a delay (default 750ms — apps like Notion / 飞书
///     consume the pasteboard asynchronously after Cmd+V) and only if the
///     clipboard at that moment still equals the text we wrote. If the user
///     copied something else in the interim, we leave their copy alone.
///
/// The read path (`TextReader`) doesn't use this — its restore is synchronous
/// because Cmd+C results are read back immediately, so we know the
/// pasteboard state at restore time without delay.
public actor ClipboardRestoreCoordinator {
    public static let shared = ClipboardRestoreCoordinator()

    /// Default delay before attempting restore. Tuned to outlast the slowest
    /// observed paste consumer (飞书 / Notion ~500ms).
    public static let defaultDelay: Duration = .milliseconds(750)

    private struct Pending {
        let restoreID: UInt64
        let originalContent: String?
    }

    private var pending: Pending?
    private var nextID: UInt64 = 1

    public init() {}

    /// Snapshot the current clipboard and return a `restoreID` that callers
    /// later pass to `performRestore(...)` once the paste is dispatched.
    public func snapshot() -> (restoreID: UInt64, original: String?) {
        let current = NSPasteboard.general.string(forType: .string)
        let id = nextID
        nextID &+= 1
        // Concurrent triggers must reuse the *earliest* original content.
        let original = pending?.originalContent ?? current
        pending = Pending(restoreID: id, originalContent: original)
        return (id, original)
    }

    /// True if `restoreID` is still the most recent pending restore.
    public func isLatest(_ restoreID: UInt64) -> Bool {
        pending?.restoreID == restoreID
    }

    /// True iff the clipboard still equals `inserted` — the user hasn't
    /// copied something else in the interim.
    public func shouldRestore(inserted: String) -> Bool {
        NSPasteboard.general.string(forType: .string) == inserted
    }

    /// Clear pending state (e.g. user cancelled the flow).
    public func clear() {
        pending = nil
    }

    /// Wait `delay`, then restore the original clipboard if:
    ///   - this `restoreID` is still the latest, AND
    ///   - the clipboard still equals `inserted` (user didn't manually copy).
    ///
    /// Callers fire-and-forget this with `Task { await coord.performRestore(...) }`.
    public func performRestore(
        restoreID: UInt64,
        inserted: String,
        original: String?,
        after delay: Duration = ClipboardRestoreCoordinator.defaultDelay
    ) async {
        try? await Task.sleep(for: delay)

        guard isLatest(restoreID) else { return }

        // If the user has already grabbed something else, leave it alone.
        // Either way, this `restoreID` is done — clear it so the actor
        // doesn't keep stale state forever.
        defer { clearIfLatest(restoreID) }

        guard shouldRestore(inserted: inserted) else { return }

        let pb = NSPasteboard.general
        pb.clearContents()
        if let original {
            pb.setString(original, forType: .string)
        }
    }

    private func clearIfLatest(_ restoreID: UInt64) {
        if pending?.restoreID == restoreID {
            pending = nil
        }
    }
}
