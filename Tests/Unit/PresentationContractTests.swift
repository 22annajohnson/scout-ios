import Foundation
import ScoutDomain
import XCTest

final class PresentationContractTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "presentation-" + name, withExtension: "json")))
    }
    func testSharedStyledFixturesAndBackendProgressText() throws {
        for name in ["default", "alternate", "omitted-presentation"] {
            _ = try ScreenDocument.decode(fixture(name), capability: .styledComposition)
        }
        let document = try ScreenDocument.decode(fixture("alternate"), capability: .styledComposition)
        XCTAssertEqual(document.root.presentation.padding?.leading, 32)
        let intro = try XCTUnwrap(document.root.children.first { $0.id == "auth.introduction" })
        XCTAssertEqual(intro.presentation.foreground, .cyan)
        XCTAssertEqual(intro.presentation.alignment, .center)
        XCTAssertEqual(intro.presentation.spacing, 20)
        let progress = try XCTUnwrap(document.root.children.first { $0.id == "auth.progress" })
        guard case let .progress(label, accessibility, current, total) = progress.content else { return XCTFail("Missing progress") }
        XCTAssertEqual(label, "YOUR SETUP / 2 OF 4")
        XCTAssertEqual(accessibility, "Your setup, step two of four")
        XCTAssertEqual(current, 2); XCTAssertEqual(total, 4)
    }
    func testSharedStyleNegativesRejectBeforeRendering() throws {
        for name in ["excess-spacing", "excess-padding", "progress-in-form", "unknown-token", "negative-padding", "unknown-property", "progress-missing-label", "wrong-component-field", "progress-zero-total", "raw-color", "gradient-without-start", "progress-range", "fractional-spacing"] {
            XCTAssertThrowsError(try ScreenDocument.decode(fixture("invalid-" + name), capability: .styledComposition), name)
        }
    }
    func testStyleCapabilityMustBeNegotiated() throws {
        XCTAssertThrowsError(try ScreenDocument.decode(fixture("default"), capability: .composition))
        XCTAssertThrowsError(try ScreenDocument.decode(fixture("alternate"), capability: .legacyAuth))
    }
}
