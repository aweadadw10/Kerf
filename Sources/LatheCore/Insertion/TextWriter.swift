import AppKit
import CoreGraphics

/// One-shot text replacement: snapshot pasteboard → write text → Cmd+V →
/// schedule async restore.
///
/// Replicates OpenLess `insertion.rs::simulate_paste`:
///   - Pasteboard goes through `ClipboardRestoreCoordinator` so concurrent
///     triggers cooperate (latest restoreID wins, earliest snapshot kept).
///   - Restore is scheduled as a fire-and-forget detached task with default
///     750ms delay; the coordinator's `shouldRestore` guard ensures we
///     don't clobber the user's manual Cmd+C in the interim.
///   - Secure Event Input blocks the synthetic Cmd+V silently — we probe
///     first and bail with `.blockedBySecureInput`, leaving the polished
///     text on the clipboard so the user can paste manually.
public struct TextWriter {
    public enum Result: Sendable, Equatable {
        case inserted               // wrote + paste posted (clipboard will be restored)
        case copiedFallback         // wrote to clipboard but couldn't post Cmd+V
        case blockedBySecureInput   // probe said no; text left on clipboard
        case failed(String)
    }

    /// How to replace existing text in the focused field.
    public enum Mode: Sendable, Equatable {
        /// Cmd+V only. Use when:
        ///   - the user pre-selected the substring we read (`.selection`),
        ///   - or the read path already left the field in a select-all state
        ///     (`.fullValue(_, alreadySelected: true)` — the Cmd+A+Cmd+C tier).
        /// In both cases, the existing selection holds the bytes we want to
        /// overwrite, so paste replaces correctly.
        case replaceSelection

        /// Cmd+A → Cmd+V. Use when the read path returned full content via
        /// AX (`.fullValue(_, alreadySelected: false)`); the cursor is still
        /// wherever the user left it, so a bare Cmd+V would *append*. Cmd+A
        /// first guarantees the whole field is selected before paste.
        case replaceAll
    }

    private let coordinator: ClipboardRestoreCoordinator
    private let restoreDelay: Duration

    public init(
        coordinator: ClipboardRestoreCoordinator = .shared,
        restoreDelay: Duration = ClipboardRestoreCoordinator.defaultDelay
    ) {
        self.coordinator = coordinator
        self.restoreDelay = restoreDelay
    }

    public func write(_ text: String, mode: Mode = .replaceSelection) async -> Result {
        if SecureInputProbe.isActive() {
            _ = copyToClipboard(text)
            return .blockedBySecureInput
        }

        // Snapshot before overwriting so we can restore.
        let snapshot = await coordinator.snapshot()

        guard copyToClipboard(text) else {
            return .failed("Failed to write to clipboard.")
        }

        // If the read path didn't already leave the field selected, select-all
        // now so the imminent paste replaces existing content instead of
        // appending. 30ms between events matches OpenLess timing.
        if mode == .replaceAll {
            postCommandKey(virtualKey: KeyCode.a)
            try? await Task.sleep(for: .milliseconds(30))
        }

        let posted = postCommandKey(virtualKey: KeyCode.v)

        // Fire-and-forget restore. Even if `postCommandKey` returned false, the
        // shouldRestore guard inside performRestore will see the clipboard
        // still equals `text` (user never pasted) and put the original back —
        // which is correct: we didn't actually insert anything.
        let coordinator = self.coordinator
        let restoreDelay = self.restoreDelay
        Task.detached {
            await coordinator.performRestore(
                restoreID: snapshot.restoreID,
                inserted: text,
                original: snapshot.original,
                after: restoreDelay
            )
        }

        return posted ? .inserted : .copiedFallback
    }

    private func copyToClipboard(_ text: String) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()
        return pb.setString(text, forType: .string)
    }

    /// US/ANSI virtual key codes (layout-independent positions).
    private enum KeyCode {
        static let a: CGKeyCode = 0
        static let v: CGKeyCode = 9
    }

    /// Post a `Cmd + <key>` event pair via CGEvent. Returns true on success.
    @discardableResult
    private func postCommandKey(virtualKey: CGKeyCode) -> Bool {
        let source = CGEventSource(stateID: .hidSystemState)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
