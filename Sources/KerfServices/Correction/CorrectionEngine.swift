import Foundation

/// Deterministic post-LLM (or pre-write) text rewrites applied in order.
///
/// Mirrors OpenLess `correction.rs`: literal substring replacement plus a
/// single `{num}` wildcard that matches Arabic digits **and** a curated set
/// of Chinese number characters. More complex patterns are intentionally NOT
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
    /// Placeholder users put inside `pattern` (and optionally `replacement`)
    /// to match a numeric token. Mirrors the literal `{num}` in OpenLess.
    public static let numToken = "{num}"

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

    // MARK: - Rule dispatch

    private func applyRule(_ text: String, pattern: String, replacement: String) -> String {
        let tokenCount = countOccurrences(of: Self.numToken, in: pattern)

        if tokenCount == 0 {
            // Plain literal substitution. If the replacement still has a
            // `{num}` we'd produce a literal `{num}` in output — reject by
            // returning text unchanged, matching OpenLess's "malformed rule
            // is inert" semantics.
            if replacement.contains(Self.numToken) { return text }
            return text.replacingOccurrences(of: pattern, with: replacement)
        }

        // OpenLess only supports exactly one `{num}` per pattern. Anything
        // more complex (two tokens, etc.) is treated as malformed/inert.
        if tokenCount != 1 { return text }

        return applyNumRule(text, pattern: pattern, replacement: replacement)
    }

    private func countOccurrences(of needle: String, in haystack: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchRange = haystack.startIndex..<haystack.endIndex
        while let found = haystack.range(of: needle, range: searchRange) {
            count += 1
            searchRange = found.upperBound..<haystack.endIndex
        }
        return count
    }

    // MARK: - {num} matcher

    /// Walk `text`; for each occurrence of `prefix` followed by a run of
    /// number characters followed by `suffix`, replace the whole match
    /// with `replacement` where `{num}` interpolates the matched digits.
    private func applyNumRule(_ text: String, pattern: String, replacement: String) -> String {
        guard let tokenRange = pattern.range(of: Self.numToken) else { return text }
        let prefix = String(pattern[..<tokenRange.lowerBound])
        let suffix = String(pattern[tokenRange.upperBound...])
        // Pattern would match anywhere ("`{num}`" alone) — reject as
        // ambiguous to avoid accidentally replacing every digit run.
        if prefix.isEmpty && suffix.isEmpty { return text }

        var output = ""
        var cursor = text.startIndex

        while cursor < text.endIndex {
            // 1) Find next prefix match (or token start if prefix is empty).
            guard let (matchStart, tokenStart) = nextPrefixMatch(
                in: text, from: cursor, prefix: prefix
            ) else {
                output.append(contentsOf: text[cursor...])
                break
            }

            // 2) Consume the contiguous run of number characters at tokenStart.
            guard let tokenEnd = consumeNumberRun(in: text, from: tokenStart) else {
                // No digits where we expected — emit literal up to next char
                // and continue searching past it.
                let next = nextCharBoundary(in: text, after: matchStart)
                output.append(contentsOf: text[cursor..<next])
                cursor = next
                continue
            }

            // 3) Check the suffix sits immediately after the digit run.
            let afterToken = text[tokenEnd...]
            guard afterToken.hasPrefix(suffix) else {
                let next = nextCharBoundary(in: text, after: matchStart)
                output.append(contentsOf: text[cursor..<next])
                cursor = next
                continue
            }
            let matchEnd = text.index(tokenEnd, offsetBy: suffix.count)

            // 4) Commit: text before the prefix, then the interpolated replacement.
            output.append(contentsOf: text[cursor..<matchStart])
            let captured = String(text[tokenStart..<tokenEnd])
            output.append(
                replacement.replacingOccurrences(of: Self.numToken, with: captured)
            )
            cursor = matchEnd
        }

        return output
    }

    /// Find next position where `prefix` matches at or after `from`.
    /// Returns (matchStart, tokenStart) — equal when prefix is empty.
    private func nextPrefixMatch(
        in text: String,
        from: String.Index,
        prefix: String
    ) -> (matchStart: String.Index, tokenStart: String.Index)? {
        if prefix.isEmpty {
            // Empty prefix — token starts at first number character.
            guard let start = nextNumberStart(in: text, from: from) else { return nil }
            return (start, start)
        }
        guard let r = text.range(of: prefix, range: from..<text.endIndex) else {
            return nil
        }
        return (r.lowerBound, r.upperBound)
    }

    private func nextNumberStart(in text: String, from: String.Index) -> String.Index? {
        var idx = from
        while idx < text.endIndex {
            if Self.isNumberChar(text[idx]) { return idx }
            idx = text.index(after: idx)
        }
        return nil
    }

    private func consumeNumberRun(in text: String, from: String.Index) -> String.Index? {
        var end = from
        var consumed = false
        while end < text.endIndex, Self.isNumberChar(text[end]) {
            end = text.index(after: end)
            consumed = true
        }
        return consumed ? end : nil
    }

    private func nextCharBoundary(in text: String, after idx: String.Index) -> String.Index {
        idx < text.endIndex ? text.index(after: idx) : text.endIndex
    }

    /// Character is part of a number token. Mirrors OpenLess's curated set:
    /// ASCII digits + Chinese number characters that show up in voice /
    /// dictation-style speech ("两粒" → "两例", "几个" → "几次", etc.).
    static func isNumberChar(_ ch: Character) -> Bool {
        if ch.isASCII, ch.isNumber { return true }
        return chineseNumberChars.contains(ch)
    }

    private static let chineseNumberChars: Set<Character> = [
        "零", "〇",
        "一", "二", "两", "兩", "三", "四", "五", "六", "七", "八", "九",
        "十", "百", "千", "万", "萬", "亿", "億",
        "几", "幾",
    ]
}
