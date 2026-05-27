import XCTest
@testable import LatheCore

final class ClipboardRestoreCoordinatorTests: XCTestCase {

    func test_snapshot_assigns_monotonic_ids() async {
        let coord = ClipboardRestoreCoordinator()
        let a = await coord.snapshot()
        let b = await coord.snapshot()
        XCTAssertLessThan(a.restoreID, b.restoreID)
    }

    func test_only_latest_id_is_considered_current() async {
        let coord = ClipboardRestoreCoordinator()
        let first = await coord.snapshot()
        let second = await coord.snapshot()
        let firstIsLatest = await coord.isLatest(first.restoreID)
        let secondIsLatest = await coord.isLatest(second.restoreID)
        XCTAssertFalse(firstIsLatest)
        XCTAssertTrue(secondIsLatest)
    }
}
