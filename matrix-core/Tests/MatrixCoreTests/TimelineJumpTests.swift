@testable import MatrixCore
import XCTest

final class TimelineJumpTests: XCTestCase {
    func testHiddenOriginalLeavesVisibleHistoryAlone() {
        var first: String? = "recent"
        let visible = [("first", "$first"), ("recent", "$recent")]
        XCTAssertNil(revealEvent("$cleared", in: visible, context: 5, firstShown: &first))
        XCTAssertEqual(first, "recent")
        XCTAssertNil(revealEvent("$cleared", in: [], context: 5, firstShown: &first))
        XCTAssertEqual(first, "recent")
        XCTAssertNil(revealEvent("", in: [("pending", "")], context: 5, firstShown: &first))
        XCTAssertEqual(first, "recent")
    }

    func testOffscreenOriginalWidensTheWindowWithoutDroppingEarlierRows() {
        var first: String? = "row-20"
        let rows = (0..<40).map { ("row-\($0)", "$event-\($0)") }
        XCTAssertEqual(revealEvent("$event-9", in: rows, context: 5, firstShown: &first), "row-9")
        XCTAssertEqual(first, "row-4")
        XCTAssertEqual(revealEvent("$event-30", in: rows, context: 5, firstShown: &first), "row-30")
        XCTAssertEqual(first, "row-4")
        XCTAssertEqual(revealEvent("$event-1", in: rows, context: 5, firstShown: &first), "row-1")
        XCTAssertEqual(first, "row-0")
    }

    func testEventStillResolvesAfterTheSdkReplacesItsRowId() {
        var first: String? = "old-row"
        let rows = [("before", "$before"), ("new-row", "$same-event")]
        XCTAssertEqual(revealEvent("$same-event", in: rows, context: 5, firstShown: &first), "new-row")
        XCTAssertEqual(first, "before")
    }
}
