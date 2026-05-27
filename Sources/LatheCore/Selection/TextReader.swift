import AppKit
import ApplicationServices
import CoreGraphics

/// Captures the text the user wants polished.
///
/// **Two-tier strategy** (modeled on OpenLess `selection.rs`):
///   1. **AX selected text** — `kAXFocusedUIElement → kAXSelectedTextAttribute`.
///      Non-invasive: doesn't touch clipboard or post synthetic keys. If the
///      user had a selection, we use it and the writer replaces just that
///      span.
///   2. **Cmd+A → Cmd+C with sentinel** — write a UUID sentinel to the
///      clipboard, simulate select-all + copy, wait ~80ms, read back. If
///      the clipboard still equals the sentinel → nothing was selected
///      (field empty / placeholder unselectable / Cmd+C eaten); bail with
///      `.empty`. Always restores the original clipboard before returning.
///
/// **No `kAXValueAttribute` reads.** That attribute lies in too many real
/// apps — Claude desktop, VSCode (Electron), and others either expose
/// placeholder text as the value or expose nothing at all. The Cmd+A+Cmd+C
/// round-trip is the only universally reliable discriminator between "real
/// content" and "the OS is showing me placeholder bytes". OpenLess uses
/// just `Cmd+C` (no Cmd+A) because their feature requires explicit user
/// selection; Lathe adds the Cmd+A so the common "polish my whole input"
/// flow doesn't require pre-selection.
///
/// **Terminal exception**: in terminal-class apps (Terminal.app, iTerm2,
/// Warp, Ghostty, …) `Cmd+A` selects the entire visible scrollback. There
/// we only run Tier 1 — no selection means we bail with a "请先选中" toast.
public enum TextReadResult: Sendable, Equatable {
    /// User pre-selected a substring. The OS still holds that selection
    /// after the read, so the writer can Cmd+V to replace just that span.
    case selection(String)

    /// Read the entire content of the focused field. `alreadySelected` is
    /// true when the read path itself left the field in a "select-all" state
    /// (the Cmd+A → Cmd+C tier does this); false reserved for paths that
    /// don't modify selection.
    case fullValue(String, alreadySelected: Bool)

    case empty
    case blocked(reason: String)
}

/// Protocol over `TextReader` so the Coordinator (and its tests) can substitute
/// a fake source without going through AX / pasteboard.
public protocol TextReading: Sendable {
    func read() async -> TextReadResult
}

/// Small testable wrapper around the sentinel token used to detect "Cmd+C
/// didn't actually copy anything". Kept as its own type so the matching
/// logic can be unit-tested without touching the real pasteboard.
public struct SentinelToken: Sendable, Equatable {
    public let value: String

    public init(value: String) {
        self.value = value
    }

    public static func generate() -> SentinelToken {
        SentinelToken(value: "__lathe_read_sentinel_\(UUID().uuidString)__")
    }

    /// True if `captured` is **either** the sentinel itself, nil, or empty —
    /// i.e. the simulated copy didn't produce a meaningful payload.
    public func indicatesNoCapture(_ captured: String?) -> Bool {
        guard let captured, !captured.isEmpty else { return true }
        return captured == value
    }
}

public struct TextReader: TextReading {
    /// Delay between Cmd+A and Cmd+C (lets the app finish processing select-all
    /// before we ask it to copy). 30ms matches OpenLess's empirical value.
    public var betweenKeysDelay: Duration

    /// Delay after Cmd+C before reading the clipboard back. Many apps fulfil
    /// the copy asynchronously. 80ms matches OpenLess `selection.rs`.
    public var clipboardSettleDelay: Duration

    public init(
        betweenKeysDelay: Duration = .milliseconds(30),
        clipboardSettleDelay: Duration = .milliseconds(80)
    ) {
        self.betweenKeysDelay = betweenKeysDelay
        self.clipboardSettleDelay = clipboardSettleDelay
    }

    public func read() async -> TextReadResult {
        // Secure Input mode swallows synthetic keystrokes (Cmd+A/Cmd+C posted
        // via CGEvent are silently dropped) and AX reads may also be blocked
        // depending on the host app. Surface an explicit "blocked" so the
        // Coordinator can toast a useful message.
        if SecureInputProbe.isActive() {
            return .blocked(reason: "Secure Event Input is active — Lathe cannot read this field.")
        }

        // Tier 1: AX selected text. Non-invasive, preserves user's intent.
        if let focused = focusedAXElement(),
           let text = readAXString(focused, attribute: kAXSelectedTextAttribute as String),
           !text.isEmpty {
            return .selection(text)
        }

        // Terminals: Cmd+A would grab the whole scrollback. Force users to
        // select what they want polished.
        let requireExplicitSelection: Bool = {
            guard let ctx = AppContext.current() else { return false }
            return SensitiveApps.requiresExplicitSelection(bundleID: ctx.bundleID)
        }()
        if requireExplicitSelection {
            return .blocked(reason: "在终端类 App 中请先选中要润色的文本——终端无法可靠区分输入和滚动历史。")
        }

        // Tier 2: Cmd+A + Cmd+C with sentinel + clipboard restore.
        // The sentinel test is the authoritative "real content vs placeholder"
        // discriminator — placeholders typically aren't Cmd+A-selectable, so
        // they don't survive the round-trip and the sentinel stays put.
        if let text = await readViaSimulatedCopy() {
            return .fullValue(text, alreadySelected: true)
        }

        return .empty
    }

    // MARK: - AX helpers

    private func focusedAXElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var focused: AnyObject?
        let err = AXUIElementCopyAttributeValue(
            system,
            kAXFocusedUIElementAttribute as CFString,
            &focused
        )
        guard err == .success, let focusedRef = focused else { return nil }
        return (focusedRef as! AXUIElement)
    }

    private func readAXString(_ element: AXUIElement, attribute: String) -> String? {
        var raw: AnyObject?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &raw)
        guard err == .success else { return nil }
        return raw as? String
    }

    private func readAXInt(_ element: AXUIElement, attribute: String) -> Int? {
        var raw: AnyObject?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &raw)
        guard err == .success else { return nil }
        if let n = raw as? Int { return n }
        if let n = raw as? NSNumber { return n.intValue }
        return nil
    }

    /// Diagnostic snapshot of the currently focused AX element. Lets us see
    /// what's happening in unfamiliar apps without firing the full read path
    /// (no clipboard mutation, no Cmd+A+C). Use only for logging.
    public struct AXSnapshot: Sendable {
        public let bundleID: String?
        public let appName: String?
        public let role: String?
        public let subrole: String?
        public let numberOfCharacters: Int?
        public let valuePreview: String?
        public let placeholderPreview: String?
        public let selectedTextPreview: String?
    }

    public func snapshotFocus() -> AXSnapshot {
        let ctx = AppContext.current()
        guard let element = focusedAXElement() else {
            return AXSnapshot(
                bundleID: ctx?.bundleID, appName: ctx?.displayName,
                role: nil, subrole: nil,
                numberOfCharacters: nil,
                valuePreview: nil, placeholderPreview: nil, selectedTextPreview: nil
            )
        }
        return AXSnapshot(
            bundleID: ctx?.bundleID,
            appName: ctx?.displayName,
            role: readAXString(element, attribute: kAXRoleAttribute as String),
            subrole: readAXString(element, attribute: kAXSubroleAttribute as String),
            numberOfCharacters: readAXInt(element, attribute: kAXNumberOfCharactersAttribute as String),
            valuePreview: readAXString(element, attribute: kAXValueAttribute as String).map { Self.preview($0) },
            placeholderPreview: readAXString(element, attribute: kAXPlaceholderValueAttribute as String).map { Self.preview($0) },
            selectedTextPreview: readAXString(element, attribute: kAXSelectedTextAttribute as String).map { Self.preview($0) }
        )
    }

    private static func preview(_ s: String) -> String {
        let collapsed = s.replacingOccurrences(of: "\n", with: " ")
        return collapsed.count <= 80 ? collapsed : String(collapsed.prefix(80)) + "…"
    }

    // MARK: - Cmd+A / Cmd+C with sentinel (Tier 2)

    /// US/ANSI virtual key codes (layout-independent positions).
    /// Note: with non-US keyboard layouts, virtualKey 0 maps to a different
    /// physical character; most apps still respond to Cmd+A regardless,
    /// because the Cmd modifier triggers selection-by-action rather than
    /// selection-by-character. We accept this risk for v1.
    private enum Key {
        static let a: CGKeyCode = 0
        static let c: CGKeyCode = 8
    }

    private func readViaSimulatedCopy() async -> String? {
        let pb = NSPasteboard.general
        let original = pb.string(forType: .string)

        let sentinel = SentinelToken.generate()
        pb.clearContents()
        pb.setString(sentinel.value, forType: .string)

        postCommandKey(Key.a)
        try? await Task.sleep(for: betweenKeysDelay)
        postCommandKey(Key.c)
        try? await Task.sleep(for: clipboardSettleDelay)

        let captured = pb.string(forType: .string)

        // Always restore — the read path doesn't leave the clipboard dirty.
        restoreOriginal(original)

        if sentinel.indicatesNoCapture(captured) {
            return nil
        }
        return captured
    }

    private func restoreOriginal(_ original: String?) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let original {
            pb.setString(original, forType: .string)
        }
    }

    private func postCommandKey(_ virtualKey: CGKeyCode) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
