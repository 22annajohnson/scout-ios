import XCTest
import UIKit
@testable import ScoutFeatures

@MainActor final class SwipeScrollBoundaryTests: XCTestCase {
    func testOnlyNearestCardScrollViewLosesBounce() {
        let outside = UIScrollView()
        outside.bounces = true
        let card = UIScrollView()
        card.bounces = true
        card.alwaysBounceVertical = true
        let content = UIView()
        outside.addSubview(card)
        card.addSubview(content)
        let marker = SwipeScrollBoundary.Marker()
        content.addSubview(marker)
        marker.configureAncestor()
        XCTAssertFalse(card.bounces)
        XCTAssertFalse(card.alwaysBounceVertical)
        XCTAssertTrue(card.isScrollEnabled)
        XCTAssertTrue(outside.bounces)
    }
}
