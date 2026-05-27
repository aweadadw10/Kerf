import XCTest
@testable import LatheServices
import LatheData

final class PromptBuilderTests: XCTestCase {

    private let scene = Scene(name: "日常润色", instruction: "请润色以下文本")

    func test_uses_default_prompt_when_no_app_rule() throws {
        let builder = PromptBuilder(defaultSystemPrompt: "SYSTEM_DEFAULT")
        let messages = try builder.build(appRule: nil, scene: scene, text: "hello")
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0].role, .system)
        XCTAssertEqual(messages[0].content, "SYSTEM_DEFAULT")
        XCTAssertTrue(messages[1].content.contains("hello"))
        XCTAssertTrue(messages[1].content.contains("请润色以下文本"))
    }

    func test_app_rule_overrides_default_prompt() throws {
        let rule = AppRule(bundleID: "com.test", displayName: "Test", systemPrompt: "RULE_PROMPT")
        let builder = PromptBuilder(defaultSystemPrompt: "SYSTEM_DEFAULT")
        let messages = try builder.build(appRule: rule, scene: scene, text: "hi")
        XCTAssertEqual(messages[0].content, "RULE_PROMPT")
    }

    func test_rejects_text_over_max_length() {
        let builder = PromptBuilder(maxTextLength: 10)
        let oversized = String(repeating: "a", count: 11)
        XCTAssertThrowsError(try builder.build(appRule: nil, scene: scene, text: oversized))
    }
}
