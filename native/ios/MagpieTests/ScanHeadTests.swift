import XCTest
@testable import Magpie

/// The counter's scanner head (ADR-070): one pull of the trigger takes one code.
final class ScanTriggerTests: XCTestCase {
    func testNothingIsTakenUntilTheTriggerIsPulled() {
        var trigger = ScanTrigger()
        XCTAssertFalse(trigger.accept(at: 0))
        XCTAssertFalse(trigger.isArmed)
    }

    func testOnePullTakesOneCode() {
        var trigger = ScanTrigger()
        trigger.pull(at: 10)
        XCTAssertTrue(trigger.accept(at: 10.4))
        XCTAssertFalse(trigger.accept(at: 10.5), "a second code needs a second pull")
        trigger.pull(at: 11)
        XCTAssertTrue(trigger.accept(at: 11.1))
    }

    func testAPullGivesUpAfterTheWindow() {
        var trigger = ScanTrigger()
        trigger.pull(at: 0)
        XCTAssertFalse(trigger.expire(at: ScanTrigger.window - 0.1), "still reading")
        XCTAssertTrue(trigger.expire(at: ScanTrigger.window))
        XCTAssertFalse(trigger.accept(at: ScanTrigger.window + 0.1), "too late: the camera is no longer reading")
        XCTAssertFalse(trigger.expire(at: ScanTrigger.window + 1), "a miss is told once")
    }

    func testAReadPullDoesNotAlsoMiss() {
        var trigger = ScanTrigger()
        trigger.pull(at: 0)
        XCTAssertTrue(trigger.accept(at: 1))
        XCTAssertFalse(trigger.expire(at: ScanTrigger.window))
    }

    func testPullingAgainStartsTheWindowAgain() {
        var trigger = ScanTrigger()
        trigger.pull(at: 0)
        trigger.pull(at: 2)
        XCTAssertTrue(trigger.accept(at: 4), "the second pull's window")
    }

    func testClosingLetsGo() {
        var trigger = ScanTrigger()
        trigger.pull(at: 0)
        trigger.release()
        XCTAssertFalse(trigger.accept(at: 0.1))
    }
}

final class ScanHeadPlacementTests: XCTestCase {
    func testDecodesThePagesWindow() throws {
        let json = Data(#"{"x":31.5,"y":402,"width":326,"height":104,"radius":24}"#.utf8)
        let placement = try JSONDecoder().decode(ScanHeadPlacement.self, from: json)
        XCTAssertEqual(placement.frame, CGRect(x: 31.5, y: 402, width: 326, height: 104))
        XCTAssertEqual(placement.radius, 24)
        XCTAssertFalse(placement.isEmpty)
    }

    func testAHiddenWindowIsEmpty() throws {
        let placement = try JSONDecoder().decode(ScanHeadPlacement.self, from: Data(#"{"x":0,"y":0,"width":0,"height":0}"#.utf8))
        XCTAssertTrue(placement.isEmpty)
        XCTAssertNil(placement.radius)
    }
}
