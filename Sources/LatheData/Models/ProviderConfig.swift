import Foundation

/// LLM provider configuration. OpenAI-compatible by default — any vendor
/// exposing the Chat Completions schema (DeepSeek, Ark, local Ollama / LM Studio,
/// vLLM, etc.) works by adjusting `baseURL` + `model`.
///
/// `apiKey` is **never** serialized via `Codable` — it lives in Keychain only.
public struct ProviderConfig: Codable, Hashable, Sendable {
    public var displayName: String
    public var baseURL: String
    public var model: String
    public var extraHeaders: [String: String]
    public var temperature: Double
    public var requestTimeoutSeconds: Int

    public init(
        displayName: String = "OpenAI",
        baseURL: String = "https://api.openai.com/v1",
        model: String = "gpt-4o-mini",
        extraHeaders: [String: String] = [:],
        temperature: Double = 0.3,
        requestTimeoutSeconds: Int = 30
    ) {
        self.displayName = displayName
        self.baseURL = baseURL
        self.model = model
        self.extraHeaders = extraHeaders
        self.temperature = temperature
        self.requestTimeoutSeconds = requestTimeoutSeconds
    }
}
