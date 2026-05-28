import Foundation

/// Persistence façade for non-secret preferences.
///
/// Collections (scenes / rules / provider config) go through Codable JSON;
/// primitives (bool / string) use UserDefaults natively. API keys live in
/// `KeychainStore` and never touch this store.
public final class PreferencesStore {
    public static let shared = PreferencesStore()

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - Codable

    public func get<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    public func set<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    // MARK: - Primitives

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    public func setString(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func bool(forKey key: String, default fallback: Bool) -> Bool {
        if defaults.object(forKey: key) == nil { return fallback }
        return defaults.bool(forKey: key)
    }

    public func setBool(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func int(forKey key: String, default fallback: Int) -> Int {
        if defaults.object(forKey: key) == nil { return fallback }
        return defaults.integer(forKey: key)
    }

    public func setInt(_ value: Int, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func uuid(forKey key: String) -> UUID? {
        guard let str = defaults.string(forKey: key) else { return nil }
        return UUID(uuidString: str)
    }

    public func setUUID(_ value: UUID?, forKey key: String) {
        if let value {
            defaults.set(value.uuidString, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: - Keys

    public enum Keys {
        public static let appRules = "kerf.appRules"
        public static let scenes = "kerf.scenes"
        public static let providerConfig = "kerf.providerConfig"
        public static let defaultSystemPrompt = "kerf.defaultSystemPrompt"
        public static let defaultSceneID = "kerf.defaultSceneID"
        public static let maxTextLength = "kerf.maxTextLength"
        public static let confirmTextLength = "kerf.confirmTextLength"

        /// Flipped to `true` once the first-launch onboarding wizard runs to
        /// completion. Unset on a fresh install → wizard shows; set → menu
        /// bar quietly initializes and the wizard never re-appears unless
        /// the user explicitly resets prefs.
        public static let hasOnboarded = "kerf.hasOnboarded"
    }
}
