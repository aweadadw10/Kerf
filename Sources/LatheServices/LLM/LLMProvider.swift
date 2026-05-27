import Foundation

/// Role on an LLM chat message. Matches the OpenAI Chat Completions schema.
public enum LLMRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

public struct LLMMessage: Codable, Sendable, Hashable {
    public let role: LLMRole
    public let content: String

    public init(role: LLMRole, content: String) {
        self.role = role
        self.content = content
    }
}

public enum LLMError: Error, Sendable {
    case unauthorized
    case rateLimited
    case timeout
    case badResponse(String)
    case network(String)
    case decoding(String)
    case cancelled
}

/// Abstract chat-completions interface. v1 has one concrete implementation
/// (`OpenAICompatibleClient`); a stub for Claude's native SDK is reserved.
///
/// Lathe is non-streaming end-to-end: we wait for the full polished response
/// before writing it back to the user's input field. Streaming was evaluated
/// and dropped — the read/write tier needed Cmd+A+Cmd+V on a known string,
/// and streaming a partial that's already been Cmd+A'd would produce a
/// jittery half-replaced field. The simpler one-shot path is more reliable.
public protocol LLMProvider: Sendable {
    /// One-shot completion. Returns the full assistant message.
    func complete(messages: [LLMMessage], temperature: Double) async throws -> String
}
