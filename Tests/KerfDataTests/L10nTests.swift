import XCTest
@testable import KerfData

/// Smoke tests for the localization plumbing. Doesn't try to verify the
/// active locale (xctest's locale is whatever the developer's machine is
/// set to and can't be reliably overridden mid-process); instead asserts
/// that the lookup contract holds and that no callsite-style key gets
/// silently swallowed when it's missing from the table.
final class L10nTests: XCTestCase {

    func test_known_key_returns_translated_value_not_key() {
        // Keys are dotted lower-snake-case; values are real localized text.
        // If the bundle plumbing breaks, NSLocalizedString returns the
        // key string itself — that's the failure mode we're guarding.
        let value = L10n.t("menu.preferences")
        XCTAssertNotEqual(value, "menu.preferences",
                          "Lookup returned the key itself — the .strings file isn't being loaded.")
        XCTAssertFalse(value.isEmpty)
    }

    func test_unknown_key_falls_back_to_key() {
        // Our L10n.t passes `value: key` so missing keys surface loudly
        // in the UI rather than disappearing. Lock that behavior in.
        let result = L10n.t("definitely.not.a.real.key.\(UUID().uuidString)")
        XCTAssertTrue(result.contains("definitely.not.a.real.key"))
    }

    func test_formatted_value_substitutes_arguments() {
        // toast.success carries "已润色 %d 字符  ·  %@" / "Polished %d
        // characters  ·  %@". Either translation must successfully
        // splice in the runtime values.
        let formatted = L10n.t("toast.success", 42, "日常润色")
        XCTAssertTrue(formatted.contains("42"),
                      "Numeric arg was dropped (formatter mis-wired). Got: \(formatted)")
        XCTAssertTrue(formatted.contains("日常润色") || formatted.contains("polish"),
                      "String arg was dropped. Got: \(formatted)")
    }
}
