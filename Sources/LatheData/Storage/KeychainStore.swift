import Foundation
import Security

/// Stores API keys in the macOS Keychain (service: `com.lathe.app`).
///
/// macOS Keychain prompts the user for permission on first access from this
/// process; subsequent reads in the same process are silent. To avoid the
/// "Always Allow / Deny" dialog firing repeatedly during a single dictation
/// cycle, an in-process cache wraps reads — populated on first hit, invalidated
/// on every write/delete.
///
/// All items use `kSecClassGenericPassword` with the same service ID and a
/// caller-supplied `account`. Values are UTF-8 encoded strings.
public actor KeychainStore {
    public static let shared = KeychainStore(service: "com.lathe.app")

    public enum KeychainError: Error, Sendable, Equatable {
        case unexpectedData
        case unhandledStatus(OSStatus)
    }

    private let service: String
    private var cache: [String: String] = [:]

    public init(service: String) {
        self.service = service
    }

    // MARK: - Public API

    public func read(account: String) throws -> String? {
        if let cached = cache[account] {
            return cached
        }
        let value = try performRead(account: account)
        if let value {
            cache[account] = value
        }
        return value
    }

    public func write(account: String, value: String) throws {
        try performWrite(account: account, value: value)
        cache[account] = value
    }

    public func delete(account: String) throws {
        try performDelete(account: account)
        cache.removeValue(forKey: account)
    }

    public func invalidateCache() {
        cache.removeAll()
    }

    // MARK: - Security framework primitives

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func performRead(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let string = String(data: data, encoding: .utf8) else {
                throw KeychainError.unexpectedData
            }
            return string
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unhandledStatus(status)
        }
    }

    private func performWrite(account: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.unexpectedData
        }

        // Try update first; if not found, add.
        let updateQuery = baseQuery(account: account)
        let updateAttrs: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(updateQuery as CFDictionary, updateAttrs as CFDictionary)

        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var addQuery = baseQuery(account: account)
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unhandledStatus(addStatus)
            }
        default:
            throw KeychainError.unhandledStatus(updateStatus)
        }
    }

    private func performDelete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandledStatus(status)
        }
    }
}

// MARK: - Well-known account names

public extension KeychainStore {
    enum Account {
        /// API key for the user's configured OpenAI-compatible provider.
        public static let providerAPIKey = "provider.apiKey"
    }
}
