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

    /// Whether to instruct the model to **skip** its reasoning / "thinking"
    /// phase before answering. Defaults to `true` because Kerf's whole UX
    /// is "press hotkey → text replaced in place"; an extra 5–30s of
    /// reasoning tokens is wasted latency and money for short polish
    /// tasks. We send the disable flags for every family we know about:
    ///
    /// - `reasoning_effort: "minimal"` — OpenAI o-series / GPT-5 thinking
    /// - `enable_thinking: false` — DeepSeek-V3.x, Qwen3, several Chinese
    ///   vendors
    /// - `thinking: {type: "disabled"}` — Anthropic via OpenAI-compatible
    ///   proxies
    ///
    /// Vendors that don't recognize a given field just ignore it (the
    /// OpenAI-compatible spec is lenient about extras). Power users
    /// wanting reasoning-on can flip this to `false`.
    public var disableThinking: Bool

    public init(
        displayName: String = "OpenAI",
        baseURL: String = "https://api.openai.com/v1",
        model: String = "gpt-4o-mini",
        extraHeaders: [String: String] = [:],
        temperature: Double = 0.3,
        // 60s default. 30s was too aggressive for slow relay APIs —
        // real-world measurement on xiaomimimo.com's mimo-v2-flash
        // showed the full Kerf prompt round-tripping in ~57s even with
        // reasoning_effort=low + enable_thinking=false + thinking
        // disabled (the server honored all three: reasoning_tokens=0).
        // The latency is purely upstream output speed (~1-5 tok/s).
        // Power users on fast direct endpoints (OpenAI / DeepSeek /
        // Ark, typically 1-3s) can lower this in Settings if they want
        // failures sooner.
        requestTimeoutSeconds: Int = 60,
        disableThinking: Bool = true
    ) {
        self.displayName = displayName
        self.baseURL = baseURL
        self.model = model
        self.extraHeaders = extraHeaders
        self.temperature = temperature
        self.requestTimeoutSeconds = requestTimeoutSeconds
        self.disableThinking = disableThinking
    }

    // MARK: - Codable migration

    /// Custom decoder so persisted JSON written before `disableThinking`
    /// existed (v0.1.0-alpha and the early Unreleased work) loads cleanly
    /// and defaults the new field to `true`. Without this, existing user
    /// preferences would fail to decode after upgrade and Kerf would
    /// silently reset the entire provider config.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.displayName = try c.decode(String.self, forKey: .displayName)
        self.baseURL = try c.decode(String.self, forKey: .baseURL)
        self.model = try c.decode(String.self, forKey: .model)
        self.extraHeaders = try c.decode([String: String].self, forKey: .extraHeaders)
        self.temperature = try c.decode(Double.self, forKey: .temperature)
        self.requestTimeoutSeconds = try c.decode(Int.self, forKey: .requestTimeoutSeconds)
        self.disableThinking = try c.decodeIfPresent(Bool.self, forKey: .disableThinking) ?? true
    }

    private enum CodingKeys: String, CodingKey {
        case displayName, baseURL, model, extraHeaders, temperature
        case requestTimeoutSeconds, disableThinking
    }
}
