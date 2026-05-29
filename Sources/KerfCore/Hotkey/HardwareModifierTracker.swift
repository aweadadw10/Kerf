import AppKit
import CoreGraphics
import os.log

/// Answers one question at hotkey-fire time: **are the binding's modifier keys
/// physically held on the keyboard right now?**
///
/// **Why we need this.** `NSEvent.modifierFlags` reflects whatever flags the
/// current event chain says are set. When a third-party process (an IME
/// background helper, Karabiner, Hammerspoon, BetterTouchTool) calls
/// `CGEventPost` with custom flags, the system's modifier-flag state is
/// temporarily set to whatever the synthetic event declared — so
/// `NSEvent.modifierFlags.contains([.control, .option, .shift])` can be true
/// during a forged event even though the user's fingers are nowhere near
/// those keys. That produced real "Kerf fires when I only tap right-Option"
/// reports.
///
/// **How.** We query `CGEventSource.flagsState(.hidSystemState)` on demand.
/// That returns the combined modifier state derived from the **HID system**
/// — i.e. actual keyboard hardware. Synthetic events posted from user-space
/// go in at the session level and do **not** alter the HID system state, so a
/// forged ⌃⌥⇧ reports as "not held" here and the fire is rejected.
///
/// **Why on-demand and not an event tap.** An earlier version installed a
/// `CGEventTap` and cached the latest `flagsChanged`. Taps get disabled by the
/// system (timeout / user-input) and, once disabled, the cached state froze at
/// `[]` — so every subsequent real keypress was mis-read as "modifiers not
/// held" and dropped. The hotkey would work for a while, then die until
/// relaunch. A point-in-time `flagsState` query has no tap to die, no
/// background runloop, and no staleness window. It needs no Accessibility
/// permission either.
public final class HardwareModifierTracker: @unchecked Sendable {

    private let log = Logger(subsystem: "com.kerf.app", category: "HardwareTracker")

    public init() {}

    /// Kept for API compatibility with callers that "start" the tracker at
    /// launch. There is nothing to start — `flagsState` is queried on demand.
    public func start() {
        log.info("[hwtap] using on-demand CGEventSource.flagsState(.hidSystemState) — no event tap")
    }

    /// Always available: the HID flags query needs no setup or permission, so
    /// callers can always trust `isPhysicallyHeld`.
    public var isInstalled: Bool { true }

    /// Current hardware modifier flags, queried live from the HID system
    /// state. Forged session-level events don't affect this.
    public var liveCGFlags: CGEventFlags {
        CGEventSource.flagsState(.hidSystemState)
    }

    /// True iff every modifier in `required` is physically held right now per
    /// the HID system state. `capsLock` is ignored (it's a toggle, not a
    /// chord modifier). Extra live modifiers are fine — we only require the
    /// bound ones to be present.
    public func isPhysicallyHeld(_ required: NSEvent.ModifierFlags) -> Bool {
        let normalized = required.subtracting(.capsLock)
        // CGEventFlags and NSEvent.ModifierFlags share bit positions for the
        // device-independent modifiers (shift/control/option/command), so the
        // raw-value bridge is sound for the subset test.
        let liveNS = NSEvent.ModifierFlags(rawValue: UInt(liveCGFlags.rawValue))
        return normalized.isSubset(of: liveNS)
    }
}
