import XCTest
@testable import KerfServices
import KerfCore
import KerfData

@MainActor
final class CoordinatorTests: XCTestCase {

    // MARK: - Reader stub

    struct StubReader: TextReading {
        let result: TextReadResult
        func read() async -> TextReadResult { result }
    }

    // MARK: - Provider stubs

    final class SuccessProvider: LLMProvider, @unchecked Sendable {
        let response: String
        init(response: String) { self.response = response }
        func complete(messages: [LLMMessage], temperature: Double) async throws -> String { response }
    }

    final class FailingProvider: LLMProvider, @unchecked Sendable {
        let error: LLMError
        init(error: LLMError) { self.error = error }
        func complete(messages: [LLMMessage], temperature: Double) async throws -> String { throw error }
    }

    /// Records the last message payload so tests can assert what reached the LLM.
    final class CapturingProvider: LLMProvider, @unchecked Sendable {
        let response: String
        private let lock = NSLock()
        private var captured: [LLMMessage] = []
        init(response: String) { self.response = response }
        func complete(messages: [LLMMessage], temperature: Double) async throws -> String {
            lock.lock(); captured = messages; lock.unlock()
            return response
        }
        var lastMessages: [LLMMessage] {
            lock.lock(); defer { lock.unlock() }; return captured
        }
    }

    // MARK: - Tests

    func test_empty_read_emits_failed_event() async {
        let coord = Coordinator(
            configuration: .init(provider: SuccessProvider(response: "x")),
            reader: StubReader(result: .empty),
            isAXGranted: { true }
        )
        let events = await collectEvents(coord) {
            coord.handle(.optimize)
        }
        XCTAssertTrue(events.contains(where: { if case .failed = $0 { return true }; return false }))
        // Never reached the polishing/writing stage:
        XCTAssertFalse(events.contains(where: {
            if case .stateChanged(.writing) = $0 { return true }; return false
        }))
    }

    func test_blocked_read_emits_failed_event_with_reason() async {
        let coord = Coordinator(
            configuration: .init(provider: SuccessProvider(response: "x")),
            reader: StubReader(result: .blocked(reason: "Secure Input")),
            isAXGranted: { true }
        )
        let events = await collectEvents(coord) {
            coord.handle(.optimize)
        }
        let failureReason: String? = events.lazy.compactMap {
            if case .failed(let r) = $0 { return r }; return nil
        }.first
        XCTAssertEqual(failureReason, "Secure Input")
    }

    func test_unauthorized_provider_error_emits_friendly_failure() async {
        let coord = Coordinator(
            configuration: .init(provider: FailingProvider(error: .unauthorized)),
            reader: StubReader(result: .selection("hello")),
            isAXGranted: { true }
        )
        let events = await collectEvents(coord) {
            coord.handle(.optimize)
        }
        let failureReason: String? = events.lazy.compactMap {
            if case .failed(let r) = $0 { return r }; return nil
        }.first
        XCTAssertTrue((failureReason ?? "").contains("API Key 无效"), "got: \(failureReason ?? "<nil>")")
    }

    func test_state_progresses_idle_reading_polishing_then_idle_on_failure() async {
        let coord = Coordinator(
            configuration: .init(provider: FailingProvider(error: .timeout)),
            reader: StubReader(result: .fullValue("text", alreadySelected: false)),
            isAXGranted: { true }
        )
        let events = await collectEvents(coord) {
            coord.handle(.optimize)
        }
        let states: [Coordinator.State] = events.compactMap {
            if case .stateChanged(let s) = $0 { return s }; return nil
        }
        XCTAssertEqual(states, [.reading, .polishing, .idle])
    }

    func test_text_over_max_length_is_rejected_without_invoking_confirm() async {
        let provider = SuccessProvider(response: "polished")
        let longText = String(repeating: "x", count: 20)
        let coord = Coordinator(
            configuration: .init(
                provider: provider,
                maxTextLength: 10,
                confirmTextLength: 5
            ),
            reader: StubReader(result: .selection(longText)),
            isAXGranted: { true }
        )
        let confirmCalled = LockedFlag()
        coord.confirmLongText = { _ in
            confirmCalled.set(true)
            return true
        }
        let events = await collectEvents(coord) { coord.handle(.optimize) }
        XCTAssertTrue(events.contains(where: { if case .failed = $0 { return true }; return false }))
        XCTAssertFalse(confirmCalled.get(), "confirm should NOT be called when over hard cap")
    }

    func test_text_in_confirm_range_aborts_when_user_declines() async {
        let provider = SuccessProvider(response: "polished")
        let mediumText = String(repeating: "x", count: 7)
        let coord = Coordinator(
            configuration: .init(
                provider: provider,
                maxTextLength: 100,
                confirmTextLength: 5
            ),
            reader: StubReader(result: .selection(mediumText)),
            isAXGranted: { true }
        )
        coord.confirmLongText = { _ in false }
        let events = await collectEvents(coord) { coord.handle(.optimize) }
        let failureReason: String? = events.lazy.compactMap {
            if case .failed(let r) = $0 { return r }; return nil
        }.first
        XCTAssertNotNil(failureReason)
        XCTAssertTrue(failureReason?.contains("取消") ?? false, "got: \(failureReason ?? "<nil>")")
    }

    func test_text_under_confirm_threshold_skips_confirm_entirely() async {
        let provider = FailingProvider(error: .timeout)
        let coord = Coordinator(
            configuration: .init(
                provider: provider,
                maxTextLength: 100,
                confirmTextLength: 50
            ),
            reader: StubReader(result: .selection("short")),  // 5 chars
            isAXGranted: { true }
        )
        let confirmCalled = LockedFlag()
        coord.confirmLongText = { _ in
            confirmCalled.set(true)
            return false
        }
        _ = await collectEvents(coord) { coord.handle(.optimize) }
        XCTAssertFalse(confirmCalled.get(), "confirm should NOT be called below the threshold")
    }

    func test_custom_instruction_uses_typed_text_as_scene_and_polishes() async {
        let provider = CapturingProvider(response: "polished")
        let coord = Coordinator(
            configuration: .init(provider: provider),
            reader: StubReader(result: .selection("待润色的原文")),
            isAXGranted: { true }
        )
        let instruction = "翻译为正式英文"
        let events = await collectEvents(coord) {
            coord.handle(.customInstruction(instruction))
        }

        // The typed instruction is sent to the LLM as the user-role message.
        let userMessage = provider.lastMessages.first(where: { $0.role == .user })?.content
        XCTAssertNotNil(userMessage)
        XCTAssertTrue(userMessage?.contains(instruction) ?? false, "got: \(userMessage ?? "<nil>")")

        // The completed event labels the polish with the ephemeral scene name.
        let completedScene: String? = events.lazy.compactMap {
            if case .completed(_, _, let scene, _, _, _, _) = $0 { return scene }; return nil
        }.first
        XCTAssertEqual(completedScene, L10n.t("custom.scene.name"))
    }

    func test_reentrant_trigger_is_dropped_while_in_flight() async {
        // First trigger: provider blocks indefinitely. Second trigger should
        // be ignored because state isn't .idle.
        final class BlockProvider: LLMProvider, @unchecked Sendable {
            func complete(messages: [LLMMessage], temperature: Double) async throws -> String {
                try await Task.sleep(for: .seconds(10))  // long enough to never finish in test
                return ""
            }
        }
        let coord = Coordinator(
            configuration: .init(provider: BlockProvider()),
            reader: StubReader(result: .fullValue("text", alreadySelected: false)),
            isAXGranted: { true }
        )

        _ = coord.handle(.optimize)
        // Give the first trigger a moment to advance past .idle.
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertNotEqual(coord.state, Coordinator.State.idle)

        _ = coord.handle(.optimize)  // should be silently dropped
        XCTAssertNotEqual(coord.state, Coordinator.State.idle)

        coord.cancel()
        XCTAssertEqual(coord.state, Coordinator.State.idle)
    }

    // MARK: - Helpers

    /// Capture all events emitted while `action` runs, plus the events that
    /// follow (until the coordinator returns to .idle or 2s elapses).
    private func collectEvents(
        _ coord: Coordinator,
        action: () -> Void
    ) async -> [Coordinator.Event] {
        let collected = EventBox()
        coord.onEvent = { event in
            collected.append(event)
        }
        action()

        // Wait until idle or timeout.
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            try? await Task.sleep(for: .milliseconds(20))
            if coord.state == .idle, collected.snapshot().count > 0 {
                break
            }
        }
        return collected.snapshot()
    }
}

/// Simple thread-safe collector to avoid actor hops while gathering events.
@MainActor
private final class EventBox {
    private var items: [Coordinator.Event] = []
    func append(_ event: Coordinator.Event) { items.append(event) }
    func snapshot() -> [Coordinator.Event] { items }
}

/// Lock-protected boolean for tests that need to assert "this closure ran".
final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set(_ v: Bool) { lock.lock(); value = v; lock.unlock() }
    func get() -> Bool { lock.lock(); defer { lock.unlock() }; return value }
}
