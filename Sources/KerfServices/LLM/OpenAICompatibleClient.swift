import Foundation
import KerfData
import os.log

/// OpenAI-compatible chat-completions client. Talks to any vendor that
/// implements the `/chat/completions` schema — OpenAI, DeepSeek, Ark,
/// Together, Groq, local Ollama / LM Studio / vLLM.
///
/// Non-streaming only. Streaming was evaluated and dropped: the write tier
/// is whole-field Cmd+A+Cmd+V which assumes the full polished string is
/// known upfront; piecewise streaming would interleave with the field
/// state and produce flicker.
///
/// Mirrors OpenLess `polish.rs` request/response shape.
public final class OpenAICompatibleClient: LLMProvider {
    private let config: ProviderConfig
    private let apiKeyProvider: @Sendable () async -> String?
    private let urlSession: URLSession

    /// Logs every request/response with timing + the disable-thinking
    /// flags we sent. View live in Console.app
    /// (subsystem: com.kerf.app, category: LLM) or after the fact via
    ///     log show --process Kerf --predicate \
    ///       'subsystem == "com.kerf.app" AND category == "LLM"' \
    ///       --last 10m --info
    /// The body's already non-sensitive (API key is in the
    /// Authorization header, not the JSON), so we can log it freely.
    private let log = Logger(subsystem: "com.kerf.app", category: "LLM")

    public init(
        config: ProviderConfig,
        apiKeyProvider: @escaping @Sendable () async -> String?,
        urlSession: URLSession = .shared
    ) {
        self.config = config
        self.apiKeyProvider = apiKeyProvider
        self.urlSession = urlSession
    }

    public func complete(messages: [LLMMessage], temperature: Double) async throws -> String {
        let request = try await buildRequest(messages: messages, temperature: temperature)

        // What did we actually send? Pull the body back out of the
        // URLRequest and surface the keys we care about — the rest of
        // the body is the prompt text which logs noisily.
        logRequest(request)

        let start = ContinuousClock().now
        let (data, response) = try await sendWithErrorMapping(request)
        let elapsed = ContinuousClock().now - start

        try mapHTTPStatus(response, body: data)
        let content = try decodeNonStreamContent(data)

        log.info("[llm] elapsed=\(elapsed.description, privacy: .public) responseBytes=\(data.count, privacy: .public) outputChars=\(content.count, privacy: .public)")
        return content
    }

    /// Surface the model + disable-thinking flags + payload size on
    /// every request so we can prove what's actually going over the
    /// wire (instead of guessing). Logged at info level so it shows up
    /// in Console.app without needing debug enablement.
    private func logRequest(_ request: URLRequest) {
        guard let body = request.httpBody,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            log.info("[llm] →POST \(request.url?.absoluteString ?? "?", privacy: .public) (body unreadable)")
            return
        }
        let model        = json["model"]            as? String  ?? "?"
        let reasoning    = json["reasoning_effort"] as? String  ?? "<not sent>"
        let enableThink  = json["enable_thinking"]  as? Bool
        let thinkingObj  = json["thinking"]         as? [String: Any]
        let thinkingType = thinkingObj?["type"]     as? String  ?? "<not sent>"
        let temp         = json["temperature"]      as? Double  ?? -1
        log.info("""
        [llm] →POST \(request.url?.absoluteString ?? "?", privacy: .public)
        [llm]   model=\(model, privacy: .public) temperature=\(temp, privacy: .public) bodyBytes=\(body.count, privacy: .public)
        [llm]   reasoning_effort=\(reasoning, privacy: .public)
        [llm]   enable_thinking=\(enableThink.map(String.init(describing:)) ?? "<not sent>", privacy: .public)
        [llm]   thinking.type=\(thinkingType, privacy: .public)
        """)
    }

    // MARK: - Request construction

    private func buildRequest(
        messages: [LLMMessage],
        temperature: Double
    ) async throws -> URLRequest {
        guard let url = endpointURL(for: config.baseURL) else {
            throw LLMError.badResponse("Invalid baseURL: \(config.baseURL)")
        }
        let apiKey = await apiKeyProvider()

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = TimeInterval(config.requestTimeoutSeconds)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        for (k, v) in config.extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }

        req.httpBody = try encodeBody(messages: messages, temperature: temperature)
        return req
    }

    /// Build the JSON request body. We don't use a `Codable` struct because
    /// the disable-thinking flags vary by vendor and some take nested
    /// objects (e.g. `thinking: {type: "disabled"}`). Building a
    /// `[String: Any]` and using `JSONSerialization` keeps the dynamic
    /// shape readable; we keep the dictionary ordered for predictable
    /// test diffs by writing keys in the same sequence every time.
    func encodeBody(messages: [LLMMessage], temperature: Double) throws -> Data {
        var body: [String: Any] = [
            "model": config.model,
            "messages": messages.map { [
                "role": $0.role.rawValue,
                "content": $0.content,
            ] },
            "temperature": temperature,
            "stream": false,
        ]
        if config.disableThinking {
            // OpenAI o-series / GPT-5 thinking. `low` is the broadly
            // supported minimum across all OpenAI-compatible servers we
            // tested. `minimal` is a GPT-5-only addition (Aug 2025) and
            // gets rejected by Pydantic-validated servers running the
            // older `low | medium | high` enum:
            //   {"error":{"code":"400","message":"Input should be 'low',
            //   'medium' or 'high', input='minimal'"}}
            body["reasoning_effort"] = "low"

            // DeepSeek-V3.x, Qwen3, and several Chinese vendors. Boolean
            // toggle at the top level of the request.
            body["enable_thinking"] = false

            // Anthropic via OpenAI-compatible proxies (Claude 3.7+ /
            // Sonnet 4 thinking models). Object-typed because the same
            // field with `type: "enabled"` carries a `budget_tokens`
            // child — we just send the disabled shape.
            body["thinking"] = ["type": "disabled"]
        }
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    /// Compose `<baseURL>/chat/completions`, tolerating trailing slashes on
    /// the configured base URL.
    func endpointURL(for baseURL: String) -> URL? {
        let trimmed = baseURL.hasSuffix("/")
            ? String(baseURL.dropLast())
            : baseURL
        return URL(string: trimmed + "/chat/completions")
    }

    // MARK: - Networking

    private func sendWithErrorMapping(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await urlSession.data(for: request)
        } catch let urlError as URLError {
            switch urlError.code {
            case .timedOut, .cannotConnectToHost:
                throw LLMError.timeout
            case .cancelled:
                throw LLMError.cancelled
            default:
                throw LLMError.network(urlError.localizedDescription)
            }
        } catch {
            throw LLMError.network(error.localizedDescription)
        }
    }

    private func mapHTTPStatus(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.badResponse("Response was not HTTP.")
        }
        switch http.statusCode {
        case 200..<300:
            return
        case 401, 403:
            throw LLMError.unauthorized
        case 429:
            throw LLMError.rateLimited
        default:
            let preview = bodyPreview(body)
            throw LLMError.badResponse("HTTP \(http.statusCode): \(preview)")
        }
    }

    private func bodyPreview(_ data: Data, limit: Int = 200) -> String {
        let s = String(data: data, encoding: .utf8) ?? "<binary>"
        return s.count <= limit ? s : String(s.prefix(limit)) + "…"
    }

    // MARK: - Decoding

    func decodeNonStreamContent(_ data: Data) throws -> String {
        let response: ChatCompletionResponse
        do {
            response = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        } catch {
            throw LLMError.decoding("Failed to decode chat completion: \(error.localizedDescription)")
        }
        guard let content = response.choices.first?.message.content, !content.isEmpty else {
            throw LLMError.badResponse("Response had no content in choices[0].message.content")
        }
        return content
    }
}

// MARK: - Wire types

// Request body is built dynamically via `JSONSerialization` (see
// `encodeBody`) because the disable-thinking flags vary per vendor and
// some take nested objects. The response shape is stable enough to stay
// a `Codable` struct.

struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let role: String?
            let content: String?
        }
        let message: Message
    }
    let choices: [Choice]
}
