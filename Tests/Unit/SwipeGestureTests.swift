import XCTest
import ScoutDomain

final class SwipeGestureTests: XCTestCase {
    func testDistanceAndVelocityRequireDeliberateHorizontalMotion() {
        XCTAssertEqual(SwipeGesturePolicy.decision(x: 120, y: 10, velocityX: 0, width: 392), .like)
        XCTAssertEqual(SwipeGesturePolicy.decision(x: -120, y: 10, velocityX: 0, width: 392), .pass)
        XCTAssertEqual(SwipeGesturePolicy.decision(x: 30, y: 0, velocityX: 900, width: 392), .like)
        XCTAssertNil(SwipeGesturePolicy.decision(x: 30, y: 0, velocityX: -900, width: 392))
        XCTAssertNil(SwipeGesturePolicy.decision(x: 12, y: 0, velocityX: 1400, width: 392))
        XCTAssertNil(SwipeGesturePolicy.decision(x: 90, y: 0, velocityX: 100, width: 392))
        XCTAssertNil(SwipeGesturePolicy.decision(x: 120, y: 140, velocityX: 900, width: 392))
        XCTAssertNil(SwipeGesturePolicy.decision(x: .infinity, y: 0, velocityX: 900, width: 392))
        XCTAssertEqual(SwipeGesturePolicy.progress(x: -300, width: 392), 1)
    }
}
