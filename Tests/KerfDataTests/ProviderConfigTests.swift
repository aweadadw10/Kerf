import XCTest
@testable import KerfData

final class ProviderConfigTests: XCTestCase {

    func test_default_disables_thinking() {
        // The whole point: Kerf is a low-latency text-polish tool, so a
        // fresh config out of the box must opt out of reasoning so
        // models like DeepSeek-V3.1 / Qwen3 / o-series don't add 10s+
        // of latency per polish.
        XCTAssertTrue(ProviderConfig().disableThinking)
    }

    func test_decodes_legacy_json_without_disable_thinking_field() throws {
        // v0.1.0-alpha and early Unreleased builds serialized
        // ProviderConfig without `disableThinking`. After upgrade we
        // must keep loading that JSON or the entire user provider
        // config (Base URL, model, headers, timeout) silently resets to
        // defaults — way worse than just defaulting one new field.
        let legacy = """
        {
          "displayName": "OpenAI",
          "baseURL": "https://api.openai.com/v1",
          "model": "gpt-4o-mini",
          "extraHeaders": {},
          "temperature": 0.3,
          "requestTimeoutSeconds": 30
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ProviderConfig.self, from: legacy)
        XCTAssertEqual(decoded.model, "gpt-4o-mini")
        XCTAssertEqual(decoded.temperature, 0.3)
        // The missing field defaults to true — the safer choice for
        // existing users on an arbitrary model.
        XCTAssertTrue(decoded.disableThinking)
    }

    func test_round_trip_preserves_disable_thinking_false() throws {
        // Power users who explicitly opt back into reasoning need their
        // preference to survive a save/load cycle. Catches accidental
        // omission from CodingKeys or the encoder path.
        let original = ProviderConfig(disableThinking: false)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ProviderConfig.self, from: data)
        XCTAssertFalse(decoded.disableThinking)
    }
}
