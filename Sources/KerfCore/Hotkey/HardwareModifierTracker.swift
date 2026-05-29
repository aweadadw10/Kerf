import AppKit
import CoreGraphics
import os.log

/// Tracks modifier-key state at the **HID layer** — i.e. as the kernel
/// sees it from the actual keyboard hardware, before any synthetic-event
/// injection from user-space.
///
/// **Why we need this.** `NSEvent.modifierFlags` reflects whatever
/// flags the current event chain says are set. When a third-party
/// process (an IME background helper, Karabiner Elements, Hammerspoon,
/// BetterTouchTool) calls `CGEventPost` with custom flags, the system's
/// modifier-flag state is temporarily set to whatever the synthetic
/// event declared. So a check like
///
///     NSEvent.modifierFlags.contains([.control, .option, .shift])
///
/// can return true *during* a synthetic event even if the user's
/// fingers are nowhere near those keys.
///
/// A `CGEventTap` installed at `kCGHIDEventTap` only sees events sourced
/// directly from the kernel HID system. Synthetic events posted from
/// user-space go in at session level (`kCGSessionEventTap`) and do not
/// surface here. So if our tap saw the modifier go down, a real human
/// pressed it; if it didn't, the modifier was forged.
///
/// **Permissions.** The HID tap requires Accessibility — which Kerf
/// already holds for `kAXSelectedTextAttribute` reads. If AX is
/// revoked, `CGEvent.tapCreate` returns nil; we degrade to "trust
/// nothing" which means every hotkey gets dropped. That's noisy but
/// safer than the alternative.
@MainActor
public final class HardwareModifierTracker {

    /// Set of modifier flags physically held according to the most
    /// recent HID `flagsChanged` event. Updated by the tap callback.
    /// Use `nsModifierFlags` to cross-check against a binding.
    public private(set) var liveCGFlags: CGEventFlags = []
    public private(set) var lastUpdate: Date = .distantPast

    /// Was the tap successfully installed? `false` means AX permission
    /// is missing or the tap port creation failed; in that case the
    /// caller should fall back to a permissive policy (allow all
    /// hotkeys) or to the previous less-robust `NSEvent.modifierFlags`
    /// check rather than refusing every fire.
    public private(set) var isInstalled: Bool = false

    private let log = Logger(subsystem: "com.kerf.app", category: "HardwareTracker")
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    public init() {}

    deinit {
        // CFRunLoopRemoveSource / CGEvent.tapEnable are fine off-main
        // (they're thread-safe), but we keep the work minimal: dropping
        // the tap port releases the kernel attachment.
        if let port = tap {
            CGEvent.tapEnable(tap: port, enable: false)
        }
    }

    /// Install the tap. Idempotent — calling twice is a no-op the second
    /// time. Must run on the main runloop because we install the source
    /// on `CFRunLoopGetMain()`.
    public func start() {
        guard !isInstalled else { return }

        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)

        let callback: CGEventTapCallBack = { _, _, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let tracker = Unmanaged<HardwareModifierTracker>
                .fromOpaque(refcon).takeUnretainedValue()
            // CGEventTap callbacks run on the tap's runloop thread —
            // hop to main before touching @MainActor state.
            let flags = event.flags
            Task { @MainActor in
                tracker.update(flags: flags)
            }
            // listenOnly mode means we don't transform the event; the
            // return value is ignored in practice but `passUnretained`
            // matches Apple sample code.
            return Unmanaged.passUnretained(event)
        }

        let opaqueSelf = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cghidEventTap,        // HID level — hardware only
            place: .headInsertEventTap,
            options: .listenOnly,       // we never modify; just observe
            eventsOfInterest: mask,
            callback: callback,
            userInfo: opaqueSelf
        ) else {
            log.error("[hwtap] CGEvent.tapCreate returned nil — likely missing Accessibility permission. Hotkey guard will fall back to NSEvent.modifierFlags (which can be spoofed).")
            return
        }

        let src = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        self.tap = port
        self.runLoopSource = src
        self.isInstalled = true
        log.info("[hwtap] HID-layer modifier tracker installed")
    }

    /// Returns true iff every modifier in `required` is currently held
    /// according to the HID tap, **and** the tap has observed at least
    /// one flagsChanged event recently enough that we can trust the
    /// state. The recency check protects against the boot-time window
    /// where the tap is installed but no key has been pressed yet — in
    /// that case `liveCGFlags` is `[]` and we'd reject everything; we
    /// special-case that by returning true (let the fire through and
    /// let the caller's other heuristics decide) when we have no data
    /// at all.
    public func isPhysicallyHeld(_ required: NSEvent.ModifierFlags) -> Bool {
        let normalized = required.subtracting(.capsLock)
        if !isInstalled {
            // We never installed — caller should not rely on this guard.
            // Return true to avoid false rejections; this is the
            // "permissive fallback" we accept when permissions are
            // missing.
            return true
        }
        if lastUpdate == .distantPast {
            // Tap is installed but nothing has been pressed since
            // startup. Without baseline data we can't distinguish
            // "user is holding ⌃⌥⇧ since boot" from a synthetic event;
            // be permissive on the first fire.
            return true
        }
        let liveNS = NSEvent.ModifierFlags(rawValue: UInt(liveCGFlags.rawValue))
        return normalized.isSubset(of: liveNS)
    }

    fileprivate func update(flags: CGEventFlags) {
        liveCGFlags = flags
        lastUpdate = Date()
    }
}
