import XCTest
import UIKit
import SwiftUI
@testable import ScoutFeatures

@MainActor final class SwipeScrollBoundaryTests: XCTestCase {
    func testAspectFillCannotResizeTheGalleryOrItsOverlayBounds() {
        for size in [CGSize(width: 100, height: 400), CGSize(width: 400, height: 100), CGSize(width: 200, height: 200)] {
            let photo = UIGraphicsImageRenderer(size: size).image { context in
                context.fill(CGRect(origin: .zero, size: size))
            }
            let surface = SwipePhotoSurface { Image(uiImage: photo).resizable().scaledToFill() }
            let host = UIHostingController(rootView: surface)
            for frame in [CGSize(width: 343, height: 556), CGSize(width: 390, height: 680)] {
                XCTAssertEqual(host.sizeThatFits(in: frame), frame, "Photo size: \(size)")
            }
        }
    }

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
