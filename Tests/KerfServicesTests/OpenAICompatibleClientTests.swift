import XCTest
@testable import KerfServices
import KerfData

final class OpenAICompatibleClientTests: XCTestCase {

    // MARK: - URL composition

    func test_endpoint_url_appends_chat_completions() {
        let client = makeClient()
        XCTAssertEqual(
            client.endpointURL(for: "https://api.openai.com/v1")?.absoluteString,
            "https://api.openai.com/v1/chat/completions"
        )
    }

    func test_endpoint_url_tolerates_trailing_slash() {
        let client = makeClient()
        XCTAssertEqual(
            client.endpointURL(for: "https://api.openai.com/v1/")?.absoluteString,
            "https://api.openai.com/v1/chat/completions"
        )
    }

    func test_endpoint_url_works_with_local_ollama() {
        let client = makeClient()
        XCTAssertEqual(
            client.endpointURL(for: "http://localhost:11434/v1")?.absoluteString,
            "http://localhost:11434/v1/chat/completions"
        )
    }

    // MARK: - Decoding

    func test_decode_returns_first_choice_content() throws {
        let client = makeClient()
        let json = """
        {
          "choices": [
            { "message": { "role": "assistant", "content": "polished text" } }
          ]
        }
        """.data(using: .utf8)!
        XCTAssertEqual(try client.decodeNonStreamContent(json), "polished text")
    }

    func test_decode_throws_when_choices_empty() {
        let client = makeClient()
        let json = #"{"choices": []}"#.data(using: .utf8)!
        XCTAssertThrowsError(try client.decodeNonStreamContent(json)) { err in
            if case LLMError.badResponse = err { return }
            XCTFail("expected .badResponse, got \(err)")
        }
    }

    func test_decode_throws_when_content_missing() {
        let client = makeClient()
        let json = #"{"choices": [{"message": {"role": "assistant"}}]}"#.data(using: .utf8)!
        XCTAssertThrowsError(try client.decodeNonStreamContent(json)) { err in
            if case LLMError.badResponse = err { return }
            XCTFail("expected .badResponse, got \(err)")
        }
    }

    func test_decode_throws_decoding_error_on_malformed_json() {
        let client = makeClient()
        let json = "not valid json".data(using: .utf8)!
        XCTAssertThrowsError(try client.decodeNonStreamContent(json)) { err in
            if case LLMError.decoding = err { return }
            XCTFail("expected .decoding, got \(err)")
        }
    }

    // MARK: - Request body — disable-thinking flags

    func test_body_carries_disable_thinking_flags_by_default() throws {
        // Default ProviderConfig() has disableThinking = true, so a fresh
        // client should send the full disable set every request. This is
        // the *production* path — losing it would silently regress
        // latency on any reasoning-capable model the user points at.
        let client = makeClient()
        let data = try client.encodeBody(
            messages: [LLMMessage(role: .user, content: "ping")],
            temperature: 0.3
        )
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(json["reasoning_effort"] as? String, "low",
                       "OpenAI o-series reasoning_effort missing — note we use 'low' not 'minimal' because older Pydantic-validated servers reject 'minimal' (GPT-5-only enum value)")
        XCTAssertEqual(json["enable_thinking"] as? Bool, false,
                       "DeepSeek-V3.x / Qwen3 flag missing")
        let thinking = json["thinking"] as? [String: String]
        XCTAssertEqual(thinking?["type"], "disabled",
                       "Anthropic-style thinking-disabled object missing")
        // Sanity: the regular fields are still there.
        XCTAssertEqual(json["stream"] as? Bool, false)
        XCTAssertEqual(json["model"] as? String, "gpt-4o-mini")
    }

    func test_body_omits_disable_flags_when_user_opts_in() throws {
        // Power users running on a reasoning-capable model who genuinely
        // want the thinking phase can flip disableThinking = false. The
        // wire body should then look like the original (pre-feature)
        // shape — no reasoning_effort, no enable_thinking, no thinking
        // object — to avoid muddying the request with vendor-specific
        // hints the user explicitly didn't ask for.
        let config = ProviderConfig(disableThinking: false)
        let client = OpenAICompatibleClient(config: config, apiKeyProvider: { "k" })
        let data = try client.encodeBody(
            messages: [LLMMessage(role: .user, content: "ping")],
            temperature: 0.3
        )
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertNil(json["reasoning_effort"])
        XCTAssertNil(json["enable_thinking"])
        XCTAssertNil(json["thinking"])
    }

    // MARK: - HTTP status mapping (end-to-end via stub URLProtocol)

    func test_200_returns_content() async throws {
        StubURLProtocol.handler = { _ in
            let json = """
            {"choices":[{"message":{"role":"assistant","content":"hi there"}}]}
            """.data(using: .utf8)!
            let resp = HTTPURLResponse(url: URL(string: "https://x/y")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (resp, json)
        }
        let client = makeStubbedClient()
        let result = try await client.complete(messages: [LLMMessage(role: .user, content: "hi")], temperature: 0.3)
        XCTAssertEqual(result, "hi there")
    }

    func test_401_maps_to_unauthorized() async {
        StubURLProtocol.handler = { _ in
            let resp = HTTPURLResponse(url: URL(string: "https://x/y")!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (resp, Data())
        }
        let client = makeStubbedClient()
        do {
            _ = try await client.complete(messages: [LLMMessage(role: .user, content: "x")], temperature: 0.3)
            XCTFail("expected throw")
        } catch LLMError.unauthorized {
            // ok
        } catch {
            XCTFail("expected .unauthorized, got \(error)")
        }
    }

    func test_429_maps_to_rate_limited() async {
        StubURLProtocol.handler = { _ in
            let resp = HTTPURLResponse(url: URL(string: "https://x/y")!, statusCode: 429, httpVersion: nil, headerFields: nil)!
            return (resp, Data())
        }
        let client = makeStubbedClient()
        do {
            _ = try await client.complete(messages: [LLMMessage(role: .user, content: "x")], temperature: 0.3)
            XCTFail("expected throw")
        } catch LLMError.rateLimited {
            // ok
        } catch {
            XCTFail("expected .rateLimited, got \(error)")
        }
    }

    func test_500_maps_to_bad_response() async {
        StubURLProtocol.handler = { _ in
            let resp = HTTPURLResponse(url: URL(string: "https://x/y")!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (resp, "boom".data(using: .utf8)!)
        }
        let client = makeStubbedClient()
        do {
            _ = try await client.complete(messages: [LLMMessage(role: .user, content: "x")], temperature: 0.3)
            XCTFail("expected throw")
        } catch LLMError.badResponse {
            // ok
        } catch {
            XCTFail("expected .badResponse, got \(error)")
        }
    }

    // MARK: - Helpers

    private func makeClient() -> OpenAICompatibleClient {
        OpenAICompatibleClient(
            config: ProviderConfig(),
            apiKeyProvider: { "test-key" }
        )
    }

    private func makeStubbedClient() -> OpenAICompatibleClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        return OpenAICompatibleClient(
            config: ProviderConfig(baseURL: "https://stub.test/v1"),
            apiKeyProvider: { "test-key" },
            urlSession: session
        )
    }
}

// MARK: - Stub URLProtocol

final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        let (response, data) = handler(request)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
