import XCTest
@testable import KerfServices
import KerfData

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

    func test_user_input_is_wrapped_in_user_input_tags() throws {
        // Locks the framing that prevents the "model returns the scene
        // example verbatim" bug. If the wrapping ever regresses to the
        // old "scene_instruction + \n---\n + text" shape, this test
        // catches it. The check is on both tag presence AND ordering
        // (closing tag must come *after* the actual content).
        let builder = PromptBuilder(defaultSystemPrompt: "S")
        let messages = try builder.build(appRule: nil, scene: scene, text: "哦")
        let content = messages[1].content

        XCTAssertTrue(content.contains("<USER_INPUT>"),
                      "missing opening tag — model can't tell instruction from content")
        XCTAssertTrue(content.contains("</USER_INPUT>"),
                      "missing closing tag — model may treat trailing whitespace as part of input")

        let opening = content.range(of: "<USER_INPUT>")!
        let actualText = content.range(of: "哦")!
        let closing = content.range(of: "</USER_INPUT>")!
        XCTAssertLessThan(opening.lowerBound, actualText.lowerBound)
        XCTAssertLessThan(actualText.upperBound, closing.lowerBound)
    }

    func test_user_input_preserved_verbatim_even_for_short_inputs() throws {
        // The motivating bug was a 1-char input ("哦") being swallowed.
        // Verify the wrapped content equals the input character-for-
        // character, with no trimming or replacement.
        let builder = PromptBuilder(defaultSystemPrompt: "S")
        for input in ["哦", "OK", " ", "a\nb"] {
            let messages = try builder.build(appRule: nil, scene: scene, text: input)
            let content = messages[1].content
            // Extract whatever lives between the tags.
            guard let open = content.range(of: "<USER_INPUT>\n"),
                  let close = content.range(of: "\n</USER_INPUT>") else {
                XCTFail("tags missing for input \(input.debugDescription)")
                continue
            }
            let extracted = String(content[open.upperBound..<close.lowerBound])
            XCTAssertEqual(extracted, input,
                           "input \(input.debugDescription) was mutated to \(extracted.debugDescription)")
        }
    }
}
