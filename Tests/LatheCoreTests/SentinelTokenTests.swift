import XCTest
@testable import LatheCore

final class SentinelTokenTests: XCTestCase {

    func test_generated_token_has_lathe_prefix() {
        let token = SentinelToken.generate()
        XCTAssertTrue(token.value.hasPrefix("__lathe_read_sentinel_"))
        XCTAssertTrue(token.value.hasSuffix("__"))
    }

    func test_generated_tokens_are_unique() {
        let a = SentinelToken.generate()
        let b = SentinelToken.generate()
        XCTAssertNotEqual(a.value, b.value)
    }

    func test_nil_captured_indicates_no_capture() {
        let token = SentinelToken.generate()
        XCTAssertTrue(token.indicatesNoCapture(nil))
    }

    func test_empty_captured_indicates_no_capture() {
        let token = SentinelToken.generate()
        XCTAssertTrue(token.indicatesNoCapture(""))
    }

    func test_sentinel_echo_indicates_no_capture() {
        let token = SentinelToken(value: "__lathe_read_sentinel_FIXED__")
        XCTAssertTrue(token.indicatesNoCapture(token.value))
    }

    func test_real_text_indicates_capture() {
        let token = SentinelToken.generate()
        XCTAssertFalse(token.indicatesNoCapture("hello world"))
    }
}
