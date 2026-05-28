import Combine
import Foundation
import KerfCore
import KerfData
import KerfServices

/// Single source of truth for all user-facing preferences. SwiftUI views bind
/// to `@Published` properties via `@EnvironmentObject`; AppDelegate observes
/// `objectWillChange` to rebuild the Coordinator's `Configuration` when the
/// user edits anything.
///
/// Persistence is layered:
///   - Collections (`scenes`, `appRules`, `provider`) → `PreferencesStore`
///     (JSON in UserDefaults).
///   - Primitives (`defaultSystemPrompt`, `streamingEnabled`, `defaultSceneID`)
///     → `PreferencesStore` (native UserDefaults types).
///   - `apiKey` → `KeychainStore` (asynchronous load on init).
///
/// All writes are debounced 300ms so rapid typing in `TextField` doesn't hit
/// disk on every keystroke.
public final class AppPreferences: ObservableObject {
    // MARK: - Observable state

    @Published public var provider: ProviderConfig
    @Published public var apiKey: String
    @Published public var scenes: [Scene]
    @Published public var appRules: [AppRule]
    @Published public var defaultSystemPrompt: String
    @Published public var defaultSceneID: UUID?

    /// Hard cap. Reads above this character count are refused outright.
    @Published public var maxTextLength: Int

    /// Soft warning. Reads in the range (confirmTextLength, maxTextLength]
    /// trigger a confirmation dialog before consuming tokens.
    @Published public var confirmTextLength: Int

    /// Persisted ledger of completed polishes (newest first). Loaded from
    /// `HistoryStore` on init; mutations flow through `appendHistory(...)`
    /// / `deleteHistoryEntry(id:)` / `clearHistory()` so the in-memory and
    /// on-disk views stay in sync.
    @Published public private(set) var history: [HistoryEntry]

    /// Shared default system prompt. Single source of truth lives in
    /// `PromptBuilder.defaultSystemPromptValue` — we re-export it here
    /// so AppRule editors and Settings → 通用 read it without a direct
    /// dependency on KerfServices' internals.
    public static let defaultSystemPromptFallback = PromptBuilder.defaultSystemPromptValue

    private let prefs: PreferencesStore
    private let keychain: KeychainStore
    private let historyStore: HistoryStore
    private var saveCancellables: Set<AnyCancellable> = []

    public init(
        prefs: PreferencesStore = .shared,
        keychain: KeychainStore = .shared,
        historyStore: HistoryStore = .shared
    ) {
        self.prefs = prefs
        self.keychain = keychain
        self.historyStore = historyStore

        let loadedScenes = prefs.get([Scene].self, forKey: PreferencesStore.Keys.scenes) ?? Scene.defaults
        self.provider = prefs.get(ProviderConfig.self, forKey: PreferencesStore.Keys.providerConfig) ?? ProviderConfig()
        self.scenes = loadedScenes
        self.appRules = prefs.get([AppRule].self, forKey: PreferencesStore.Keys.appRules) ?? []
        self.defaultSystemPrompt = prefs.string(forKey: PreferencesStore.Keys.defaultSystemPrompt)
            ?? Self.defaultSystemPromptFallback
        self.defaultSceneID = prefs.uuid(forKey: PreferencesStore.Keys.defaultSceneID) ?? loadedScenes.first?.id
        self.maxTextLength = prefs.int(forKey: PreferencesStore.Keys.maxTextLength, default: 4000)
        self.confirmTextLength = prefs.int(forKey: PreferencesStore.Keys.confirmTextLength, default: 1000)
        self.apiKey = ""
        self.history = historyStore.all()

        loadAPIKey()
        Self.publishPlaceholders(from: self.appRules)
        installAutoSave()
    }

    // MARK: - History

    /// Append a fresh entry. Trims to `HistoryStore.maxEntries` automatically.
    public func appendHistory(
        originalText: String,
        polishedText: String,
        sceneName: String,
        appBundleID: String,
        appDisplayName: String
    ) {
        let entry = HistoryEntry(
            originalText: originalText,
            polishedText: polishedText,
            sceneName: sceneName,
            appBundleID: appBundleID,
            appDisplayName: appDisplayName
        )
        historyStore.append(entry)
        history = historyStore.all()
    }

    public func deleteHistoryEntry(id: UUID) {
        historyStore.remove(id: id)
        history = historyStore.all()
    }

    public func clearHistory() {
        historyStore.clearAll()
        history = []
    }

    /// Compose `[bundleID: Set<placeholder>]` from the current rule list and
    /// push it into `SensitiveApps`. Called on init + every time appRules
    /// changes so the read path always sees fresh user placeholders.
    private static func publishPlaceholders(from rules: [AppRule]) {
        var dict = [String: Set<String>]()
        for rule in rules where rule.enabled && !rule.emptyPlaceholders.isEmpty {
            let trimmed = rule.emptyPlaceholders
                .map { $0 }                        // already strings
                .filter { !$0.isEmpty }
            if trimmed.isEmpty { continue }
            dict[rule.bundleID, default: []].formUnion(trimmed)
        }
        SensitiveApps.setUserPlaceholders(dict)
    }

    // MARK: - Async Keychain load

    private func loadAPIKey() {
        Task { [weak self] in
            guard let self else { return }
            let value = (try? await self.keychain.read(account: KeychainStore.Account.providerAPIKey)) ?? ""
            await MainActor.run { [weak self] in
                guard let self else { return }
                // Skip publish if the user has typed something in the field
                // before the Keychain read returned — their typed value wins.
                if self.apiKey.isEmpty { self.apiKey = value }
            }
        }
    }

    // MARK: - Auto-save plumbing

    private func installAutoSave() {
        let prefs = self.prefs
        let keychain = self.keychain
        let debounce: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(300)

        $provider
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { prefs.set($0, forKey: PreferencesStore.Keys.providerConfig) }
            .store(in: &saveCancellables)

        $scenes
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { prefs.set($0, forKey: PreferencesStore.Keys.scenes) }
            .store(in: &saveCancellables)

        $appRules
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { rules in
                prefs.set(rules, forKey: PreferencesStore.Keys.appRules)
                Self.publishPlaceholders(from: rules)
            }
            .store(in: &saveCancellables)

        $defaultSystemPrompt
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { prefs.setString($0, forKey: PreferencesStore.Keys.defaultSystemPrompt) }
            .store(in: &saveCancellables)

        $defaultSceneID
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { prefs.setUUID($0, forKey: PreferencesStore.Keys.defaultSceneID) }
            .store(in: &saveCancellables)

        $maxTextLength
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { prefs.setInt($0, forKey: PreferencesStore.Keys.maxTextLength) }
            .store(in: &saveCancellables)

        $confirmTextLength
            .dropFirst()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { prefs.setInt($0, forKey: PreferencesStore.Keys.confirmTextLength) }
            .store(in: &saveCancellables)

        // API key: longer debounce + Keychain write/delete.
        $apiKey
            .dropFirst()
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { value in
                Task {
                    if value.isEmpty {
                        try? await keychain.delete(account: KeychainStore.Account.providerAPIKey)
                    } else {
                        try? await keychain.write(account: KeychainStore.Account.providerAPIKey, value: value)
                    }
                }
            }
            .store(in: &saveCancellables)
    }

    // MARK: - Coordinator integration

    /// Build a fresh `Coordinator.Configuration` snapshot. Environment-variable
    /// overrides (`KERF_*`) win over UI-stored values so devs can force a
    /// config without touching the Settings UI.
    public func makeCoordinatorConfiguration(
        env: [String: String] = ProcessInfo.processInfo.environment
    ) -> Coordinator.Configuration {
        let providerConfig = ProviderConfig(
            displayName: env["KERF_PROVIDER_NAME"] ?? provider.displayName,
            baseURL: env["KERF_BASE_URL"] ?? provider.baseURL,
            model: env["KERF_MODEL"] ?? provider.model,
            extraHeaders: provider.extraHeaders,
            temperature: env["KERF_TEMPERATURE"].flatMap { Double($0) } ?? provider.temperature,
            requestTimeoutSeconds: provider.requestTimeoutSeconds
        )

        let effectiveAPIKey = (env["KERF_API_KEY"]?.isEmpty == false ? env["KERF_API_KEY"] : nil)
            ?? (apiKey.isEmpty ? nil : apiKey)

        let snapshotKey = effectiveAPIKey
        let client = OpenAICompatibleClient(
            config: providerConfig,
            apiKeyProvider: { @Sendable in snapshotKey }
        )

        let resolvedDefaultScene = scenes.first(where: { $0.id == defaultSceneID })
            ?? scenes.first
            ?? Scene.defaults[0]

        return Coordinator.Configuration(
            provider: client,
            promptBuilder: PromptBuilder(
                defaultSystemPrompt: defaultSystemPrompt,
                maxTextLength: maxTextLength
            ),
            corrector: CorrectionEngine(),
            defaultScene: resolvedDefaultScene,
            appRules: appRules,
            correctionRules: [],
            temperature: providerConfig.temperature,
            maxTextLength: maxTextLength,
            confirmTextLength: confirmTextLength
        )
    }
}
