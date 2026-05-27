import Foundation

/// Apps where the read path needs to behave differently because "the whole
/// focused field" doesn't mean what it usually means.
///
/// Terminals are the canonical case: AX focused element is the whole pty
/// session, so reading `AXValue` returns the entire visible scrollback, and
/// Cmd+A → Cmd+C makes it worse — selects/copies the whole terminal contents.
/// We'd happily ship that to the LLM as "the user's input" and then write
/// the polished version back over the prompt line. Not great.
///
/// Solution: in these hosts, Lathe **only** acts on text the user has
/// explicitly selected (Tier 1 of the read path). If nothing is selected,
/// fail cleanly with a toast asking the user to select first. Lathe stays
/// usable in terminals for the legitimate case (polish a paragraph I just
/// pasted into Claude Code) without ever hoovering up the scrollback.
public enum SensitiveApps {
    /// Bundle IDs of common terminal emulators where full-field reads and
    /// Cmd+A+Cmd+C fallback are unsafe.
    public static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",           // macOS Terminal.app
        "com.googlecode.iterm2",        // iTerm2
        "dev.warp.Warp-Stable",         // Warp
        "dev.warp.Warp-Preview",        // Warp Preview
        "com.mitchellh.ghostty",        // Ghostty
        "co.zeit.hyper",                // Hyper
        "io.alacritty",                 // Alacritty
        "org.alacritty",                // Alacritty (alt ID)
        "net.kovidgoyal.kitty",         // kitty
        "com.github.wez.wezterm",       // WezTerm
        "org.tabby",                    // Tabby Terminal
    ]

    /// True if Lathe should restrict reads to the user's explicit AX selection
    /// in this app (skip Cmd+A+Cmd+C fallback).
    ///
    /// Note: TUI apps that run *inside* an IDE's embedded terminal (Cursor /
    /// VS Code / Zed) cannot currently be detected here because the frontmost
    /// app is the IDE itself. Users running e.g. Claude Code (CLI) in VS
    /// Code's integrated terminal will still get the normal read strategy —
    /// known limitation.
    public static func requiresExplicitSelection(bundleID: String) -> Bool {
        terminalBundleIDs.contains(bundleID)
    }
}
