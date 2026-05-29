import AppKit
import Combine
import KerfCore
import KerfData
import KerfServices
import KerfUI
import KeyboardShortcuts
import os.log

/// Lifecycle owner. Hides the Dock icon at runtime (LSUIElement in Info.plist
/// would be cleaner, but until we have an Xcode bundle target this works for
/// `swift run`). Wires the menu bar, hotkeys, Coordinator, and Toast.
///
/// Week 4 deliverable: `AppPreferences` is the single source of truth for
/// provider / scenes / app rules; UI changes are debounced and pushed back
/// into the Coordinator with `update(configuration:)`. Toast surfaces
/// success/failure/busy events so users don't need to tail Console.app.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = Logger(subsystem: "com.kerf.app", category: "AppDelegate")
    private let menuBar = MenuBarController()
    private let hotkeys = HotkeyManager()
    /// HID-level modifier tracker. Started in `applicationDidFinishLaunching`
    /// and consulted by `looksSynthetic` to filter out CGEvents posted by
    /// IMEs / remappers that spoof `NSEvent.modifierFlags`.
    private let hardwareModifiers = HardwareModifierTracker()
    private var coordinator: Coordinator?
    private var cancellables: Set<AnyCancellable> = []

    /// Global Esc monitor. Installed only while a flow is in flight (polish /
    /// write states); removed when the Coordinator goes back to idle so we
    /// don't intercept Esc during normal app usage. Not consumed — the host
    /// app still sees the key event.
    private var escMonitor: Any?

    /// True while menu-bar Pause is on. Used to short-circuit hotkey
    /// callbacks; we don't actually unregister with KeyboardShortcuts so
    /// the user's bindings stay intact.
    private var paused: Bool = false

    /// Hotkey debounce. A real-world user reported phantom triggers
    /// while switching IMEs (right-Option held to cycle Sogou input).
    /// Carbon shouldn't fire a ⌃⌥⇧K binding on just Option, but some
    /// IMEs are known to emit synthetic key events during state
    /// transitions; if two of those land within ~50 ms of each other
    /// we treat them as a single fire. Defensive ms threshold —
    /// real human double-press is ~150-250 ms apart, so 250 ms is the
    /// upper bound for what we suppress.
    private var lastHotkeyFire: Date = .distantPast
    private static let hotkeyDebounceInterval: TimeInterval = 0.25

    /// Settings window is an AppKit-hosted SwiftUI view because SwiftUI's
    /// `Settings { ... }` scene + `showSettingsWindow:` selector doesn't work
    /// reliably in accessory-policy menu-bar apps.
    private lazy var settingsWindow = SettingsWindowController(prefs: prefs)

    /// First-launch wizard. Same AppKit-hosted pattern as settings.
    private lazy var onboardingWindow = OnboardingWindowController(prefs: prefs)

    /// Sparkle owner. Starting `SPUStandardUpdaterController` on init kicks
    /// off the background scheduler (honors `SUEnableAutomaticChecks` +
    /// `SUScheduledCheckInterval` from Info.plist).
    private lazy var updater = UpdaterController()

    /// Raycast-style centered translucent panel for picking a scene.
    private let scenePanel = ScenePanelController()

    /// Centered translucent input box for a free-form custom instruction.
    private let customInstructionPanel = CustomInstructionPanelController()

    /// Shared with the Settings window via `@EnvironmentObject`.
    let prefs = AppPreferences()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Production launches set `LSUIElement = true` in Info.plist, so
        // the activation policy is already `.accessory`. We still force it
        // here as a belt-and-suspenders fallback for `swift run` dev mode
        // (no bundle, no Info.plist) and for any future Xcode scheme that
        // forgets to flip the plist.
        NSApp.setActivationPolicy(.accessory)
        menuBar.install(
            openSettings: { [weak self] in self?.settingsWindow.show() },
            togglePause: { [weak self] in self?.togglePause() },
            openOnboarding: { [weak self] in self?.onboardingWindow.show() },
            checkForUpdates: { [weak self] in self?.updater.checkForUpdates() }
        )

        checkAndReportAccessibilityStatus()
        // Start the HID-layer tracker BEFORE hotkey registration so by
        // the time any callback fires we have a populated modifier
        // baseline. Tap install needs AX permission; if we don't have
        // it yet (first launch, before the user toggled the switch),
        // the tracker stays uninstalled and `isPhysicallyHeld` returns
        // true permissively — the regular synthetic-flag guard still
        // applies.
        hardwareModifiers.start()
        bootstrapCoordinator()
        observePreferenceChanges()
        startHotkeys()

        // First-launch wizard. Deferred one runloop tick so the menu bar
        // is fully installed before the window asks for activation —
        // otherwise the very first launch occasionally produces a
        // "ghost" menu bar icon that only renders after the wizard
        // closes.
        DispatchQueue.main.async { [weak self] in
            self?.onboardingWindow.showIfNeeded()
        }
    }

    // MARK: - Pause / resume

    private func togglePause() {
        paused.toggle()
        menuBar.setPaused(paused)
        if paused {
            terminal("[pause] Hotkeys silenced.")
            ToastNotification.shared.show(L10n.t("toast.paused"), kind: .info, duration: 1.6)
        } else {
            terminal("[pause] Hotkeys resumed.")
            ToastNotification.shared.show(L10n.t("toast.resumed"), kind: .success, duration: 1.6)
        }
    }

    // MARK: - Permissions

    private func checkAndReportAccessibilityStatus() {
        switch AccessibilityPermission.current() {
        case .granted:
            log.info("[ax] Accessibility granted ✓")
            terminal("[ax] Accessibility granted ✓")
            return
        case .denied:
            break
        }

        // First-launch path (especially after a fresh .app install — the
        // bundled binary has a different codesign Identifier than `swift
        // run`, so any prior AX grant doesn't carry over). Fire the system
        // prompt; macOS shows a "Open System Settings" dialog *and* writes
        // a denied row into the AX table so the user can flip it on later.
        let prompted = AccessibilityPermission.requestWithPrompt()
        log.warning("[ax] Accessibility NOT granted (after prompt: \(prompted == .granted, privacy: .public)). Add Kerf in System Settings → Privacy → Accessibility, then restart.")
        terminal("[ax] ⚠️ Accessibility NOT granted — system prompt shown. Add Kerf in System Settings, then restart.")

        // Belt-and-suspenders: even if the user dismisses the system
        // dialog, our toast offers a one-tap deeplink. Stays up for 10s
        // so a brand-new user has time to read it.
        ToastNotification.shared.show(
            L10n.t("toast.ax.requestPrompt"),
            kind: .warning,
            duration: 10
        )

        // If the prompt was dismissed (still denied), also open the
        // Accessibility pane directly so the user lands one click away
        // from the toggle. Delayed slightly so the system prompt has
        // already animated in.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            AccessibilityPermission.openSystemSettings()
        }
    }

    // MARK: - Coordinator

    private func bootstrapCoordinator() {
        let initialConfig = prefs.makeCoordinatorConfiguration()
        let effectiveBaseURL = ProcessInfo.processInfo.environment["KERF_BASE_URL"] ?? prefs.provider.baseURL
        let effectiveModel = ProcessInfo.processInfo.environment["KERF_MODEL"] ?? prefs.provider.model
        log.info("[provider] baseURL=\(effectiveBaseURL, privacy: .public) model=\(effectiveModel, privacy: .public)")
        terminal("[provider] baseURL=\(effectiveBaseURL) model=\(effectiveModel)")

        let coord = Coordinator(configuration: initialConfig)
        coord.onEvent = { [weak self] event in
            self?.handle(event: event)
        }
        coord.confirmLongText = { @MainActor @Sendable [weak self] count in
            await self?.askUserToConfirmLongText(count: count) ?? false
        }
        self.coordinator = coord
    }

    /// Synchronous-feeling confirmation via NSAlert. Returns true if user
    /// chose to proceed. Always activates Kerf momentarily so the alert
    /// surfaces above the user's app.
    private func askUserToConfirmLongText(count: Int) async -> Bool {
        let threshold = prefs.confirmTextLength
        let alert = NSAlert()
        alert.messageText = L10n.t("alert.longText.title", count)
        alert.informativeText = L10n.t("alert.longText.message", threshold)
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.t("alert.longText.confirm"))
        alert.addButton(withTitle: L10n.t("alert.longText.cancel"))
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        return response == .alertFirstButtonReturn
    }

    /// Rebuild Coordinator configuration whenever the user edits any pref.
    /// 500ms debounce is generous enough to coalesce rapid typing in
    /// TextField bindings.
    private func observePreferenceChanges() {
        prefs.objectWillChange
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                let config = self.prefs.makeCoordinatorConfiguration()
                self.coordinator?.update(configuration: config)
                self.log.debug("[cfg] Coordinator reloaded (provider=\(self.prefs.provider.model, privacy: .public))")
            }
            .store(in: &cancellables)
    }

    private func handle(event: Coordinator.Event) {
        switch event {
        case .stateChanged(let state):
            log.debug("[state] → \(String(describing: state), privacy: .public)")
            terminal("[state] → \(state)")
            switch state {
            case .reading:
                ToastNotification.shared.show(L10n.t("toast.reading"), kind: .progress, duration: nil)
            case .polishing:
                ToastNotification.shared.show(L10n.t("toast.polishing"), kind: .progress, duration: nil)
                installEscCancelMonitor()
            case .writing:
                ToastNotification.shared.show(L10n.t("toast.writing"), kind: .progress, duration: nil)
            case .idle:
                removeEscCancelMonitor()
            }
        case .completed(let result, let chars, let scene, let originalText, let polishedText, let appBundleID, let appDisplayName):
            log.info("[done] scene=\(scene, privacy: .public) chars=\(chars, privacy: .public) result=\(String(describing: result), privacy: .public)")
            terminal("[done] scene=\(scene) chars=\(chars) result=\(result)")

            // Persist to history regardless of write outcome — even when
            // `copiedFallback` / `blockedBySecureInput` keeps the polished
            // text in the clipboard rather than injecting, users still
            // benefit from being able to recover it from history later.
            prefs.appendHistory(
                originalText: originalText,
                polishedText: polishedText,
                sceneName: scene,
                appBundleID: appBundleID,
                appDisplayName: appDisplayName
            )

            switch result {
            case .inserted:
                ToastNotification.shared.show(
                    L10n.t("toast.success", chars, scene),
                    kind: .success
                )
            case .copiedFallback:
                ToastNotification.shared.show(
                    L10n.t("toast.copied"),
                    kind: .warning,
                    duration: 3.5
                )
            case .blockedBySecureInput:
                ToastNotification.shared.show(
                    L10n.t("toast.secureInput"),
                    kind: .warning,
                    duration: 4
                )
            case .failed(let reason):
                ToastNotification.shared.show(L10n.t("toast.writeFail", reason), kind: .error, duration: 4)
            }
        case .failed(let reason):
            log.warning("[fail] \(reason, privacy: .public)")
            terminal("[fail] \(reason)")

            // Special-case the AX-denied failure: a 4-second toast isn't
            // recoverable, so we also re-open System Settings so the user
            // can flip the permission on without hunting for the pane.
            if reason == Coordinator.axDeniedReason {
                ToastNotification.shared.show(reason, kind: .error, duration: 10)
                AccessibilityPermission.openSystemSettings()
            } else {
                ToastNotification.shared.show(reason, kind: .error, duration: 4)
            }
        }
    }

    // MARK: - Hotkeys

    private func startHotkeys() {
        hotkeys.start(
            onOptimize: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    if self.paused {
                        self.terminal("[pause] ⌃⌥⇧K ignored (Kerf paused)")
                        return
                    }
                    if self.looksSynthetic(label: "⌃⌥⇧K", name: .silentOptimize) { return }
                    if self.suppressedByDebounce(label: "⌃⌥⇧K") { return }
                    self.logHotkeyFire(label: "⌃⌥⇧K")
                    // Capture context immediately, before any potential UI flips.
                    let ctx = AppContext.current()
                    self.logAXSnapshot(prefix: "⌃⌥⇧K")
                    let accepted = self.coordinator?.handle(.optimize, capturedContext: ctx) ?? false
                    if !accepted {
                        self.terminal("[hk] ⌃⌥⇧K dropped — Kerf is still busy with the previous request")
                        ToastNotification.shared.show("Kerf 正忙，请稍候", kind: .warning, duration: 1.5)
                    }
                }
            },
            onScenePanel: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    if self.paused {
                        self.terminal("[pause] ⌃⌥⇧J ignored (Kerf paused)")
                        return
                    }
                    if self.looksSynthetic(label: "⌃⌥⇧J", name: .scenePanel) { return }
                    if self.suppressedByDebounce(label: "⌃⌥⇧J") { return }
                    self.logHotkeyFire(label: "⌃⌥⇧J")
                    self.handleScenePanelHotkey()
                }
            },
            onCustomInstruction: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    if self.paused {
                        self.terminal("[pause] ⌃⌥⇧L ignored (Kerf paused)")
                        return
                    }
                    if self.looksSynthetic(label: "⌃⌥⇧L", name: .customInstruction) { return }
                    if self.suppressedByDebounce(label: "⌃⌥⇧L") { return }
                    self.logHotkeyFire(label: "⌃⌥⇧L")
                    self.handleCustomInstructionHotkey()
                }
            }
        )
        log.info("[hotkey] Listening: silentOptimize=⌃⌥⇧K, scenePanel=⌃⌥⇧J, customInstruction=⌃⌥⇧L")
        terminal("[hotkey] Listening: silentOptimize=⌃⌥⇧K, scenePanel=⌃⌥⇧J, customInstruction=⌃⌥⇧L")
        terminal("Kerf is ready — focus any text field and press ⌃⌥⇧K. Ctrl-C in this terminal to quit.")
    }

    /// Reject Carbon hotkey fires that don't have the live modifier
    /// state to back them up. **This is the real fix for the
    /// IME-injection bug.**
    ///
    /// Symptom we caught in the wild: the user pressed ⇧⌘ + Space
    /// (their IME's switch shortcut). Carbon's `RegisterEventHotKey`
    /// fired our `silentOptimize` binding (carbonModifiers=6656 = ⌃⌥⇧,
    /// carbonKeyCode=40 = K), but `NSEvent.modifierFlags` at the
    /// moment of fire showed only `[.shift, .command]`. That mismatch
    /// is the IME's background helper emitting a synthetic ⌃⌥⇧K event
    /// the user never actually typed.
    ///
    /// Logic: read the actually-bound modifier set via
    /// `KeyboardShortcuts.getShortcut(for:)` (so a user who's rebound
    /// to e.g. ⌃F12 still works), check that every bound modifier is
    /// also held in `NSEvent.modifierFlags`. If even one is missing,
    /// the fire is synthetic and we drop it. Extra live modifiers
    /// (like the IME's ⇧⌘ still being held) are fine — we only check
    /// that the expected ones are physically pressed.
    ///
    /// Drop bias is safe: false negatives (rejecting a real keypress)
    /// just means the user retries; false positives (accepting a
    /// synthetic event) trigger an unwanted polish, which is much
    /// worse UX.
    private func looksSynthetic(label: String, name: KeyboardShortcuts.Name) -> Bool {
        guard let shortcut = KeyboardShortcuts.getShortcut(for: name) else {
            // No binding registered (user cleared it). Can't enforce
            // anything; let it through.
            return false
        }
        let expected = shortcut.modifiers
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(.capsLock)

        // PRIMARY check — HID-layer tap. Synthetic events from IMEs /
        // remappers never reach kCGHIDEventTap, so this is the
        // definitive "did the user actually press these keys" signal.
        // The previous NSEvent.modifierFlags check was defeated by
        // CGEventPost-injected events that include forged flags;
        // confirmed in the wild via captured logs showing a hotkey fire
        // with live=[.control,.option,.shift] when the user hadn't
        // touched any of those keys.
        if !hardwareModifiers.isPhysicallyHeld(expected) {
            let hidFlags = NSEvent.ModifierFlags(
                rawValue: UInt(hardwareModifiers.liveCGFlags.rawValue)
            )
            let missing = expected.subtracting(hidFlags)
            log.warning("[hk] \(label, privacy: .public) rejected as synthetic (HID) — expected \(self.describe(expected), privacy: .public) not physically held; hardware reports \(self.describe(hidFlags), privacy: .public) (missing \(self.describe(missing), privacy: .public))")
            terminal("[hk] \(label) rejected as synthetic (HID layer) — bound modifiers \(describe(expected)) not on the keyboard right now (hardware=\(describe(hidFlags)), missing=\(describe(missing))). An IME or keyboard remapper injected this event.")
            return true
        }

        // BACKUP check — NSEvent.modifierFlags. Catches the (rare) case
        // where the HID tap isn't installed (no AX permission) but the
        // synthetic-event source forgot to forge the flags.
        let live = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !expected.isSubset(of: live) {
            let missing = expected.subtracting(live)
            log.warning("[hk] \(label, privacy: .public) rejected as synthetic (NSEvent) — expected \(self.describe(expected), privacy: .public) but live state \(self.describe(live), privacy: .public) (missing \(self.describe(missing), privacy: .public))")
            terminal("[hk] \(label) rejected as synthetic (NSEvent fallback) — bound modifiers \(describe(expected)) not in live state (live=\(describe(live)), missing=\(describe(missing))).")
            return true
        }
        return false
    }

    /// Stringify modifier flags for log output. Inline-friendly: shows
    /// the symbolic key names (`.control`, `.option`, etc.) in a
    /// consistent order so log diffs are easy to read.
    private func describe(_ flags: NSEvent.ModifierFlags) -> String {
        var parts: [String] = []
        if flags.contains(.control)  { parts.append(".control") }
        if flags.contains(.option)   { parts.append(".option")  }
        if flags.contains(.shift)    { parts.append(".shift")   }
        if flags.contains(.command)  { parts.append(".command") }
        if flags.contains(.capsLock) { parts.append(".capsLock") }
        if flags.contains(.function) { parts.append(".function") }
        return parts.isEmpty ? "[<none>]" : "[\(parts.joined(separator: ", "))]"
    }

    /// Drop fires that arrive within `hotkeyDebounceInterval` of the
    /// previous fire. Surfaces the suppression in stderr so a user
    /// chasing phantom triggers can see them being filtered out.
    private func suppressedByDebounce(label: String) -> Bool {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastHotkeyFire)
        guard elapsed < Self.hotkeyDebounceInterval else {
            lastHotkeyFire = now
            return false
        }
        let ms = Int(elapsed * 1000)
        log.warning("[hk] \(label, privacy: .public) debounced — last fire was \(ms, privacy: .public) ms ago")
        terminal("[hk] \(label) debounced — only \(ms) ms since last fire (threshold \(Int(Self.hotkeyDebounceInterval * 1000)) ms). If you didn't double-tap, an IME or accessibility tool is probably emitting synthetic events.")
        return true
    }

    /// Snapshot the **live** modifier-flag state at the moment the
    /// Carbon hotkey callback runs. If a user reports "Kerf fires when
    /// I only press right-Option", the stderr line here will say
    /// `modifiers=[.option]` instead of `[.control, .option, .shift]`,
    /// proving that whatever produced the event was not a real
    /// ⌃⌥⇧K keystroke — it was a synthetic event from an IME or a
    /// remapper (Karabiner / BetterTouchTool / IME background
    /// component). Cheap call; no AX, no permissions needed.
    private func logHotkeyFire(label: String) {
        let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let line = "[hk] \(label) fired — live modifiers=\(describe(flags))"
        log.info("\(line, privacy: .public)")
        terminal(line)
    }

    private func handleScenePanelHotkey() {
        // Re-entrancy: if Coordinator is in flight, dropping the panel is
        // safer than queueing — it would be operating on stale context anyway.
        if let state = coordinator?.state, state != .idle {
            terminal("[hk] ⌃⌥⇧J dropped — Kerf is still busy")
            ToastNotification.shared.show("Kerf 正忙，请稍候", kind: .warning, duration: 1.5)
            return
        }

        let ctx = AppContext.current()
        let ctxLabel = ctx.map { "\($0.displayName) (\($0.bundleID))" } ?? "<no frontmost app>"
        log.info("[scenePanel] fired — front=\(ctxLabel, privacy: .public)")
        terminal("[scenePanel] fired — front=\(ctxLabel)")
        logAXSnapshot(prefix: "⌃⌥⇧J")

        // We deliberately do NOT gate the panel on AX state. AX is too
        // unreliable across apps (微信 reports no focus; VSCode's Electron
        // doesn't expose value; Claude desktop shows placeholder as value).
        // Always show the panel and let the post-pick read (Cmd+A → Cmd+C
        // with sentinel) decide whether there's real content. Worst case:
        // user picks a scene on a truly empty field and sees an empty toast.
        scenePanel.show(
            scenes: prefs.scenes,
            onOpenSettings: { [weak self] in self?.settingsWindow.show() }
        ) { [weak self] selection in
            Task { @MainActor in
                guard let self else { return }
                let scene = selection.scene
                let resolvedCtx = selection.context
                let label = resolvedCtx.map { "\($0.displayName)" } ?? "<unknown>"
                self.terminal("[scenePanel] picked scene=\(scene.name) target=\(label)")
                let accepted = self.coordinator?.handle(
                    .scenePicked(scene),
                    capturedContext: resolvedCtx
                ) ?? false
                if !accepted {
                    ToastNotification.shared.show("Kerf 正忙，请稍候", kind: .warning, duration: 1.5)
                }
            }
        }
    }

    /// Custom-instruction flow (⌃⌥⇧L). Unlike the scene panel, we read the
    /// user's text **before** showing the input box so we can prompt up front
    /// when there's nothing to polish — rather than letting the user type a
    /// whole instruction and only then discovering the field was empty
    /// (per the chosen empty-text behavior). The pre-read uses the real
    /// `TextReader` path (Cmd+A+Cmd+C with sentinel), which is reliable even
    /// in apps whose AX snapshot lies (WeChat, VSCode, Claude desktop).
    ///
    /// The captured text is then **discarded**: on submit the Coordinator
    /// re-reads fresh inside its atomic read → polish → write flow (exactly
    /// like the scene panel), so the write stays robust against the panel's
    /// focus bounce and selection state is re-established at write time.
    private func handleCustomInstructionHotkey() {
        // Re-entrancy: dropping is safer than queueing on stale context.
        if let state = coordinator?.state, state != .idle {
            terminal("[hk] ⌃⌥⇧L dropped — Kerf is still busy")
            ToastNotification.shared.show("Kerf 正忙，请稍候", kind: .warning, duration: 1.5)
            return
        }

        // AX preflight: without it the read path returns empty and the prompt
        // would be misleading. Route to the System-Settings deeplink instead.
        guard AccessibilityPermission.current() == .granted else {
            terminal("[hk] ⌃⌥⇧L blocked — Accessibility not granted")
            ToastNotification.shared.show(Coordinator.axDeniedReason, kind: .error, duration: 10)
            AccessibilityPermission.openSystemSettings()
            return
        }

        let ctx = AppContext.current()
        let ctxLabel = ctx.map { "\($0.displayName) (\($0.bundleID))" } ?? "<no frontmost app>"
        log.info("[customInstruction] fired — front=\(ctxLabel, privacy: .public)")
        terminal("[customInstruction] fired — front=\(ctxLabel)")
        logAXSnapshot(prefix: "⌃⌥⇧L")

        // Pre-read gate. Runs while the user's app is still frontmost (panel
        // not yet shown), so it targets the right field.
        Task { @MainActor in
            switch await TextReader().read() {
            case .empty:
                self.terminal("[customInstruction] pre-read empty — prompting user to select text first")
                ToastNotification.shared.show(L10n.t("coord.fail.empty_read"), kind: .warning, duration: 3)
                return
            case .blocked(let reason):
                self.terminal("[customInstruction] pre-read blocked — \(reason)")
                ToastNotification.shared.show(reason, kind: .warning, duration: 3.5)
                return
            case .selection, .fullValue:
                break  // there's real content — open the input box
            }

            self.customInstructionPanel.show { [weak self] submission in
                Task { @MainActor in
                    guard let self else { return }
                    let resolvedCtx = submission.context
                    let target = resolvedCtx.map { "\($0.displayName)" } ?? "<unknown>"
                    self.terminal("[customInstruction] submit instruction=\"\(submission.instruction)\" target=\(target)")
                    let accepted = self.coordinator?.handle(
                        .customInstruction(submission.instruction),
                        capturedContext: resolvedCtx
                    ) ?? false
                    if !accepted {
                        ToastNotification.shared.show("Kerf 正忙，请稍候", kind: .warning, duration: 1.5)
                    }
                }
            }
        }
    }

    /// Mirror key events to stderr so users running via `swift run Kerf`
    /// see progress in the terminal in addition to the unified log
    /// (Console.app, subsystem `com.kerf.app`).
    private func terminal(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    // MARK: - Esc cancel

    /// Install a non-consuming global Esc monitor. While alive, any Esc
    /// keypress (anywhere) calls `Coordinator.cancel()`. The Esc itself
    /// still propagates to the user's app — global monitors can observe
    /// but cannot eat events. That's a feature, not a bug: if the user
    /// pressed Esc to close a menu *and* abort Kerf, both happen.
    private func installEscCancelMonitor() {
        if escMonitor != nil { return }
        escMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return }  // 53 = Esc
            Task { @MainActor in
                guard let self else { return }
                self.terminal("[esc] cancel requested")
                self.coordinator?.cancel()
            }
        }
    }

    private func removeEscCancelMonitor() {
        if let m = escMonitor {
            NSEvent.removeMonitor(m)
            escMonitor = nil
        }
    }

    /// Print the AX state of the currently focused element so we can debug
    /// apps where the read path goes wrong. Cheap (no clipboard mutation,
    /// no synthetic keys). Shows in stderr and in os.log.
    private func logAXSnapshot(prefix: String) {
        let snap = TextReader().snapshotFocus()
        let app = "\(snap.appName ?? "?") (\(snap.bundleID ?? "?"))"
        let role = "role=\(snap.role ?? "nil") subrole=\(snap.subrole ?? "nil")"
        let chars = snap.numberOfCharacters.map(String.init) ?? "nil"
        let value = snap.valuePreview ?? "nil"
        let placeholder = snap.placeholderPreview ?? "nil"
        let selected = snap.selectedTextPreview ?? "nil"
        let line = "[ax] \(prefix) app=\(app) \(role) chars=\(chars) value=\"\(value)\" placeholder=\"\(placeholder)\" selected=\"\(selected)\""
        log.info("\(line, privacy: .public)")
        terminal(line)
    }
}
