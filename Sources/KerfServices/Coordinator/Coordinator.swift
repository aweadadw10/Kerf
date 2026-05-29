import Foundation
import KerfCore
import KerfData

/// Central state machine driving the optimize/scene flow.
///
/// States: `.idle → .reading → .polishing → .writing → .idle`. Any failure
/// or user cancellation immediately returns to `.idle` **without touching the
/// user's original text** — that is the project's safety contract.
///
/// Lives in `KerfServices` rather than `KerfCore` because it orchestrates
/// both layers (TextReader/TextWriter from Core; PromptBuilder/LLM/Correction
/// from Services). KerfCore stays platform-only.
@MainActor
public final class Coordinator {
    public enum State: Sendable, Equatable {
        case idle
        case reading
        case polishing
        case writing
    }

    public enum Trigger: Sendable {
        case optimize
        case scenePicked(Scene)

        /// Free-form instruction the user typed into the custom-instruction
        /// panel (⌃⌥⇧L). Turned into an ephemeral `Scene` at flow time so it
        /// rides the exact same read → polish → write pipeline as a saved
        /// scene; the system prompt still supplies all the guardrails.
        case customInstruction(String)
    }

    /// Emitted out for UI surfacing (toast, menu bar spinner, logs) and
    /// for the history ledger. `originalText` is what `TextReader` saw,
    /// before any correction-engine substitution; `polishedText` is the
    /// LLM output **after** correction. Both are needed because the
    /// history pane diffs them and offers "copy original / copy polished".
    public enum Event: Sendable {
        case stateChanged(State)
        case completed(
            result: TextWriter.Result,
            characters: Int,
            scene: String,
            originalText: String,
            polishedText: String,
            appBundleID: String,
            appDisplayName: String
        )
        case failed(reason: String)
    }

    public struct Configuration: Sendable {
        public var provider: any LLMProvider
        public var promptBuilder: PromptBuilder
        public var corrector: CorrectionEngine
        public var defaultScene: Scene
        public var appRules: [AppRule]
        public var correctionRules: [CorrectionRule]
        public var temperature: Double

        /// Hard cap on captured text length. Reads above this are refused
        /// outright (matched against `String.count`, not token count).
        public var maxTextLength: Int

        /// Soft warning threshold. Reads in `(confirmTextLength, maxTextLength]`
        /// invoke the Coordinator's `confirmLongText` handler before sending
        /// to the LLM. If the handler returns false (or isn't set), the
        /// request is dropped with `.failed`.
        public var confirmTextLength: Int

        public init(
            provider: any LLMProvider,
            promptBuilder: PromptBuilder = PromptBuilder(),
            corrector: CorrectionEngine = CorrectionEngine(),
            defaultScene: Scene = Scene.defaults[0],
            appRules: [AppRule] = [],
            correctionRules: [CorrectionRule] = [],
            temperature: Double = 0.3,
            maxTextLength: Int = 4000,
            confirmTextLength: Int = 1000
        ) {
            self.provider = provider
            self.promptBuilder = promptBuilder
            self.corrector = corrector
            self.defaultScene = defaultScene
            self.appRules = appRules
            self.correctionRules = correctionRules
            self.temperature = temperature
            self.maxTextLength = maxTextLength
            self.confirmTextLength = confirmTextLength
        }
    }

    private var config: Configuration
    private let reader: any TextReading
    private let writer: TextWriter
    private var currentTask: Task<Void, Never>?
    public private(set) var state: State = .idle

    /// External subscriber for state + result events. UI binds to this in
    /// AppDelegate / SwiftUI; tests can assert against it.
    public var onEvent: (@MainActor @Sendable (Event) -> Void)?

    /// Called when captured text length exceeds `Configuration.confirmTextLength`
    /// (but is still within `maxTextLength`). Return `true` to proceed,
    /// `false` to abort. If nil, long-but-not-over-cap reads are dropped.
    /// AppDelegate wires this to an NSAlert.
    public var confirmLongText: (@MainActor @Sendable (_ characters: Int) async -> Bool)?

    /// Returns `true` when Accessibility permission is currently granted.
    /// Injectable so tests can run the flow without macOS AX (xctest is
    /// never in the AX list). Defaults to the real system probe.
    private let isAXGranted: @Sendable () -> Bool

    public init(
        configuration: Configuration,
        reader: any TextReading = TextReader(),
        writer: TextWriter = TextWriter(),
        isAXGranted: @escaping @Sendable () -> Bool = { AccessibilityPermission.current() == .granted }
    ) {
        self.config = configuration
        self.reader = reader
        self.writer = writer
        self.isAXGranted = isAXGranted
    }

    /// Replace configuration in place (used when user edits provider /
    /// rules in Settings). Doesn't interrupt an in-flight flow — the
    /// next trigger uses the new config.
    public func update(configuration: Configuration) {
        self.config = configuration
    }

    /// Entry point. Called by `HotkeyManager`. Returns `true` if the trigger
    /// was accepted, `false` if it was dropped because a flow is already
    /// running (re-entrancy guard) — callers can surface that as a "busy"
    /// toast / log line.
    ///
    /// `capturedContext` lets the caller pin the AppRule lookup to a specific
    /// frontmost app captured *before* any UI affordance (e.g. the scene panel)
    /// might have changed it. When nil, falls back to `AppContext.current()`
    /// at run time.
    @discardableResult
    public func handle(_ trigger: Trigger, capturedContext: AppContext? = nil) -> Bool {
        guard state == .idle else { return false }
        currentTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.runFlow(trigger: trigger, capturedContext: capturedContext)
        }
        return true
    }

    /// Cancel any in-flight operation. Drops back to `.idle` immediately.
    public func cancel() {
        currentTask?.cancel()
        currentTask = nil
        transition(.idle)
    }

    // MARK: - Flow

    private func runFlow(trigger: Trigger, capturedContext: AppContext? = nil) async {
        defer {
            currentTask = nil
            transition(.idle)
        }

        // 0) Permission preflight — without AX, every read path returns empty
        // and the resulting "没有读到任何文本" toast is wrong-and-misleading.
        // Fail fast with a specific message AppDelegate routes to a
        // System-Settings deeplink. Especially important right after a fresh
        // .app install: bundled binary has a different codesign Identifier
        // than `swift run`, so any prior grant doesn't carry over.
        if !isAXGranted() {
            emit(.failed(reason: Self.axDeniedReason))
            return
        }

        // 1) Read
        transition(.reading)
        let text: String
        let writeMode: TextWriter.Mode
        switch await reader.read() {
        case .selection(let s):
            text = s
            // User pre-selected the substring; preserve their selection so
            // we only replace what they highlighted.
            writeMode = .replaceSelection
        case .fullValue(let s, let alreadySelected):
            text = s
            // AX-read tier 2 didn't touch selection → must Cmd+A before paste.
            // Cmd+A+Cmd+C tier 3 already left the field in select-all → paste
            // alone replaces correctly.
            writeMode = alreadySelected ? .replaceSelection : .replaceAll
        case .empty:
            emit(.failed(reason: L10n.t("coord.fail.empty_read")))
            return
        case .blocked(let reason):
            emit(.failed(reason: reason))
            return
        }

        if Task.isCancelled { return }

        // Length gates — refuse outright above `maxTextLength`; require user
        // confirmation between `confirmTextLength` and `maxTextLength`.
        let length = text.count
        if length > config.maxTextLength {
            emit(.failed(reason: L10n.t("coord.fail.too_long", length, config.maxTextLength)))
            return
        }
        if length > config.confirmTextLength {
            let proceed = await (confirmLongText?(length) ?? false)
            if Task.isCancelled { return }
            if !proceed {
                emit(.failed(reason: L10n.t("coord.fail.confirmed_no", length)))
                return
            }
        }

        // 2) Polish — prefer caller-captured context (taken before any UI
        // affordance changed frontmost), fall back to whatever is frontmost
        // now if the caller didn't capture.
        transition(.polishing)
        let appCtx = capturedContext ?? AppContext.current()
        let appRule = appCtx.flatMap { ctx in
            config.appRules.first(where: { $0.bundleID == ctx.bundleID && $0.enabled })
        }
        let scene: Scene
        switch trigger {
        case .optimize:           scene = config.defaultScene
        case .scenePicked(let s): scene = s
        case .customInstruction(let instruction):
            // Ephemeral scene — name shows in the toast / history label;
            // temperature stays nil so the provider's default applies.
            scene = Scene(name: L10n.t("custom.scene.name"), instruction: instruction)
        }

        let messages: [LLMMessage]
        do {
            messages = try config.promptBuilder.build(appRule: appRule, scene: scene, text: text)
        } catch let PromptBuilder.BuildError.textTooLong(actual, max) {
            emit(.failed(reason: L10n.t("coord.fail.prompt_long", actual, max)))
            return
        } catch {
            emit(.failed(reason: L10n.t("coord.fail.prompt_build", error.localizedDescription)))
            return
        }

        let polished: String
        do {
            polished = try await config.provider.complete(
                messages: messages,
                temperature: scene.temperature ?? config.temperature
            )
        } catch LLMError.unauthorized {
            emit(.failed(reason: L10n.t("coord.fail.unauthorized")))
            return
        } catch LLMError.rateLimited {
            emit(.failed(reason: L10n.t("coord.fail.rate_limited")))
            return
        } catch LLMError.timeout {
            emit(.failed(reason: L10n.t("coord.fail.timeout")))
            return
        } catch LLMError.cancelled {
            emit(.failed(reason: L10n.t("coord.fail.cancelled")))
            return
        } catch is CancellationError {
            emit(.failed(reason: L10n.t("coord.fail.cancelled")))
            return
        } catch {
            emit(.failed(reason: L10n.t("coord.fail.llm_generic", error.localizedDescription)))
            return
        }

        if Task.isCancelled {
            emit(.failed(reason: L10n.t("coord.fail.cancelled")))
            return
        }

        let corrected = config.corrector.apply(polished, rules: config.correctionRules)

        // 3) Write
        transition(.writing)
        let writeResult = await writer.write(corrected, mode: writeMode)
        emit(.completed(
            result: writeResult,
            characters: corrected.count,
            scene: scene.name,
            originalText: text,
            polishedText: corrected,
            appBundleID: appCtx?.bundleID ?? "",
            appDisplayName: appCtx?.displayName ?? ""
        ))
    }

    private func transition(_ newState: State) {
        guard state != newState else { return }
        state = newState
        emit(.stateChanged(newState))
    }

    private func emit(_ event: Event) {
        onEvent?(event)
    }

    /// Sentinel key AppDelegate matches on to surface a System-Settings
    /// deeplink instead of a plain text toast. The match is by *key*, not
    /// by localized value — that way AppDelegate's `if reason == axDeniedReason`
    /// check still works when the user runs Kerf in English. (See
    /// `axDeniedReason` for the resolved string.)
    public static let axDeniedReasonKey = "coord.fail.ax_denied"

    /// Resolved (localized) version of `axDeniedReasonKey`. Used at the
    /// emission site below. Computed every call so a locale switch
    /// between sessions doesn't get stale.
    public static var axDeniedReason: String {
        L10n.t(axDeniedReasonKey)
    }
}
