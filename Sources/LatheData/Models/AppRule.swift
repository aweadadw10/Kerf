import Foundation

/// Per-app override matched by `bundleID`. Carries both:
///   - a custom `systemPrompt` used in place of `defaultSystemPrompt`, and
///   - `emptyPlaceholders` — exact-match strings that Tier 2 should treat
///     as "field is empty" even when AX returns them as the value (Claude
///     desktop's "Type / for commands" is the canonical example).
///
/// Either field can be left blank to use just the other half of the rule.
public struct AppRule: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var bundleID: String
    public var displayName: String
    public var systemPrompt: String
    public var enabled: Bool
    public var emptyPlaceholders: [String]

    public init(
        id: UUID = UUID(),
        bundleID: String,
        displayName: String,
        systemPrompt: String,
        enabled: Bool = true,
        emptyPlaceholders: [String] = []
    ) {
        self.id = id
        self.bundleID = bundleID
        self.displayName = displayName
        self.systemPrompt = systemPrompt
        self.enabled = enabled
        self.emptyPlaceholders = emptyPlaceholders
    }

    // Custom decoder so older saved data (without `emptyPlaceholders`) still
    // loads — missing field defaults to []. Encoder stays synthesized.
    private enum CodingKeys: String, CodingKey {
        case id, bundleID, displayName, systemPrompt, enabled, emptyPlaceholders
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.bundleID = try c.decode(String.self, forKey: .bundleID)
        self.displayName = try c.decode(String.self, forKey: .displayName)
        self.systemPrompt = try c.decode(String.self, forKey: .systemPrompt)
        self.enabled = try c.decode(Bool.self, forKey: .enabled)
        self.emptyPlaceholders = try c.decodeIfPresent([String].self, forKey: .emptyPlaceholders) ?? []
    }
}
