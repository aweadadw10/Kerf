import Foundation
import LatheData

/// Assembles the final `[LLMMessage]` payload from three independent sources:
///   - `appRule`  → becomes the **system** prompt (or `defaultSystemPrompt`
///                  if no rule matches the current bundleID).
///   - `scene`    → becomes the task instruction prepended to the user text.
///   - `text`     → the actual content captured by `TextReader`.
///
/// The architecture decision (confirmed with user): App rule = identity,
/// Scene = action. They concatenate rather than override.
public struct PromptBuilder: Sendable {
    public var defaultSystemPrompt: String
    public var maxTextLength: Int

    public init(
        defaultSystemPrompt: String = "你是一个帮助用户改写、润色文本的助手。只输出改写后的文本，不要添加任何前缀、解释或包装。",
        maxTextLength: Int = 8000
    ) {
        self.defaultSystemPrompt = defaultSystemPrompt
        self.maxTextLength = maxTextLength
    }

    public enum BuildError: Error, Sendable {
        case textTooLong(actual: Int, max: Int)
    }

    public func build(
        appRule: AppRule?,
        scene: Scene,
        text: String
    ) throws -> [LLMMessage] {
        if text.count > maxTextLength {
            throw BuildError.textTooLong(actual: text.count, max: maxTextLength)
        }
        let system = appRule?.systemPrompt.isEmpty == false
            ? appRule!.systemPrompt
            : defaultSystemPrompt
        let user = "\(scene.instruction)\n\n---\n\(text)"
        return [
            LLMMessage(role: .system, content: system),
            LLMMessage(role: .user, content: user),
        ]
    }
}
