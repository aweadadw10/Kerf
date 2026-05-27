import XCTest
@testable import LatheServices

final class CorrectionEngineTests: XCTestCase {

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
}
