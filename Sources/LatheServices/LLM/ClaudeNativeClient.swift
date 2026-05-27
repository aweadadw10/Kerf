import Foundation

/// Placeholder for Anthropic's native messages API (no `/v1/chat/completions`
/// shape). v1 of Lathe **does not implement** this — the OpenAI-compatible
/// path already covers Claude via Anthropic's compatibility endpoint.
///
/// Reserved so that a future "tool calls / cache control / extended
/// thinking" capability can be added without touching call sites.
public final class ClaudeNativeClient: LLMProvider {
    public init() {}

    public func complete(messages: [LLMMessage], temperature: Double) async throws -> String {
        _ = (messages, temperature)
        throw LLMError.badResponse("ClaudeNativeClient is not implemented in v1.")
    }
}
