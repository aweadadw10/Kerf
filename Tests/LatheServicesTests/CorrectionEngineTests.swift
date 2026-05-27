import XCTest
@testable import LatheServices

final class CorrectionEngineTests: XCTestCase {

    // MARK: - Literal replacement (no {num})

    func test_literal_replacement() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "几粒", replacement: "几例")
        let out = engine.apply("这里有几粒样品", rules: [rule])
        XCTAssertEqual(out, "这里有几例样品")
    }

    func test_disabled_rule_is_skipped() {
        let engine = CorrectionEngine()
        var rule = CorrectionRule(pattern: "几粒", replacement: "几例")
        rule.enabled = false
        XCTAssertEqual(engine.apply("10粒样品", rules: [rule]), "10粒样品")
    }

    func test_rule_with_replacement_token_but_no_pattern_token_is_inert() {
        let engine = CorrectionEngine()
        // No `{num}` in pattern but `{num}` in replacement — malformed; leave text alone.
        let rule = CorrectionRule(pattern: "粒", replacement: "{num}例")
        XCTAssertEqual(engine.apply("10粒样品", rules: [rule]), "10粒样品")
    }

    func test_multiple_num_tokens_in_pattern_is_inert() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}到{num}粒", replacement: "{num}例")
        XCTAssertEqual(engine.apply("3到5粒样品", rules: [rule]), "3到5粒样品")
    }

    func test_pattern_is_only_num_token_is_inert() {
        // Pure `{num}` with no anchor → too greedy; reject.
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}", replacement: "[{num}]")
        XCTAssertEqual(engine.apply("text 5 here", rules: [rule]), "text 5 here")
    }

    // MARK: - {num} wildcard with Arabic digits

    func test_num_wildcard_arabic_digits() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}粒", replacement: "{num}例")
        XCTAssertEqual(
            engine.apply("2粒样品和10粒对照", rules: [rule]),
            "2例样品和10例对照"
        )
    }

    func test_num_wildcard_with_suffix_only() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}个", replacement: "{num}次")
        XCTAssertEqual(
            engine.apply("点了 3个，又来 12个", rules: [rule]),
            "点了 3次，又来 12次"
        )
    }

    func test_num_wildcard_with_prefix_only() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "第{num}", replacement: "No.{num}")
        XCTAssertEqual(
            engine.apply("看第3章和第15章", rules: [rule]),
            "看No.3章和No.15章"
        )
    }

    // MARK: - {num} wildcard with Chinese number characters

    func test_num_wildcard_chinese_numbers() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}粒", replacement: "{num}例")
        XCTAssertEqual(
            engine.apply("两粒样品和几粒对照", rules: [rule]),
            "两例样品和几例对照"
        )
    }

    func test_num_wildcard_traditional_chinese_numbers() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}粒", replacement: "{num}例")
        XCTAssertEqual(
            engine.apply("兩粒和幾粒", rules: [rule]),
            "兩例和幾例"
        )
    }

    func test_num_wildcard_compound_chinese_number() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}人", replacement: "{num}位")
        XCTAssertEqual(
            engine.apply("一百二十三人参加", rules: [rule]),
            "一百二十三位参加"
        )
    }

    // MARK: - Edge cases

    func test_pattern_with_no_match_returns_unchanged() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "{num}粒", replacement: "{num}例")
        XCTAssertEqual(
            engine.apply("没有数字粒子", rules: [rule]),
            "没有数字粒子"
        )
    }

    func test_no_digits_after_prefix_skips_match() {
        let engine = CorrectionEngine()
        let rule = CorrectionRule(pattern: "第{num}", replacement: "Ch.{num}")
        // "第二" matches (Chinese number); "第天" doesn't (no number after 第).
        XCTAssertEqual(
            engine.apply("第二天上学，今天第天气好", rules: [rule]),
            "Ch.二天上学，今天第天气好"
        )
    }

    func test_replacement_without_token_drops_captured_digits() {
        let engine = CorrectionEngine()
        // Useful for "remove all `第N章`" → "第章"
        let rule = CorrectionRule(pattern: "第{num}章", replacement: "第章")
        XCTAssertEqual(
            engine.apply("第1章 和 第十二章", rules: [rule]),
            "第章 和 第章"
        )
    }

    func test_rules_applied_in_order() {
        let engine = CorrectionEngine()
        let rules = [
            CorrectionRule(pattern: "{num}粒", replacement: "{num}例"),
            CorrectionRule(pattern: "样本", replacement: "样品"),
        ]
        XCTAssertEqual(
            engine.apply("10粒样本", rules: rules),
            "10例样品"
        )
    }
}
