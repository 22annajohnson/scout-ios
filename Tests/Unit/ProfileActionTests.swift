import XCTest
@testable import ScoutDomain

final class ProfileActionTests: XCTestCase {
    func testNativeNavigationCannotBecomeSubmitOrCarryArbitraryDestination() throws {
        let baseline: [String: Any] = ["kind": "native", "operation": "profile.editSection", "section": "photosBio"]
        XCTAssertEqual(try ProfileAction.decode(baseline), .editSection(.photosBio))
        for (key, value) in [("kind", "submit"), ("url", "https://example.com"), ("section", "admin")] {
            var changed = baseline; changed[key] = value
            XCTAssertThrowsError(try ProfileAction.decode(changed))
        }
    }
    func testDayActionCannotApplyAnotherDayOrPublish() throws {
        let action = try ProfileAction.decode(["kind": "native", "operation": "profile.applyDay", "day": 2])
        XCTAssertNoThrow(try action.validate(section: .availability, day: 2))
        XCTAssertThrowsError(try action.validate(section: .availability, day: 3))
        XCTAssertThrowsError(try action.validate(section: .availability, day: nil))
        XCTAssertThrowsError(try ProfileAction.publish.validate(section: .availability, day: 2))
    }
    func testPhotoActionCannotEscapePhotoSectionOrAcceptServerPhotoIdentity() throws {
        let baseline: [String: Any] = ["kind": "native", "operation": "profile.removePhoto"]
        let action = try ProfileAction.decode(baseline)
        XCTAssertNoThrow(try action.validate(section: .photosBio, day: nil))
        XCTAssertThrowsError(try action.validate(section: .basics, day: nil))
        var forged = baseline; forged["photoId"] = UUID().uuidString.lowercased()
        XCTAssertThrowsError(try ProfileAction.decode(forged))
    }
}
