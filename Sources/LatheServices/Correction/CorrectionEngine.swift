import Foundation

/// Deterministic post-LLM (or pre-write) text rewrites applied in order.
///
/// Mirrors OpenLess `correction.rs`: literal substring replacement plus a
/// single `{num}` wildcard that matches Arabic digits and a curated set of
/// Chinese number characters. More complex patterns are intentionally NOT
/// exposed to keep user-supplied rules predictable.
public struct CorrectionRule: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var pattern: String
    public var replacement: String
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        pattern: String,
        replacement: String,
        enabled: Bool = true
    ) {
        self.id = id
        self.pattern = pattern
        self.replacement = replacement
        self.enabled = enabled
    }
}

public struct CorrectionEngine: Sendable {
    public init() {}

    public func apply(_ text: String, rules: [CorrectionRule]) -> String {
        var current = text
        for rule in rules where rule.enabled {
            let pattern = rule.pattern.trimmingCharacters(in: .whitespacesAndNewlines)
            if pattern.isEmpty { continue }
            current = applyRule(current, pattern: pattern, replacement: rule.replacement)
        }
        return current
    }

    private func applyRule(_ text: String, pattern: String, replacement: String) -> String {
        // TODO Week 7: port {num} wildcard handling from correction.rs
        // For now: plain replacement is enough to keep the type stable.
        text.replacingOccurrences(of: pattern, with: replacement)
    }
}
