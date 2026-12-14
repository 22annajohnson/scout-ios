import XCTest
@testable import ScoutDomain

final class ProfileContractTests: XCTestCase {
    private let actor = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    func testPinnedComposerResponseSupportsAllSectionsAndDays() throws {
        let data = try ContractTestSupport.fixture("profile-builder")
        let state = try ProfileSnapshot.decode(data, userID: actor)
        XCTAssertEqual(state.screens.count, 6)
        XCTAssertEqual(Set(state.days.keys), Set(1...7))
        XCTAssertEqual(state.nextSection, .photosBio)
        XCTAssertFalse(state.canSwipe)
        XCTAssertEqual(state.draft.firstName, "Alex")
        XCTAssertEqual(state.draft.photoIds.count, 1)
    }
    func testProfileAllowsItsOneMiBBoundWithoutChangingOtherEnvelopeLimits() throws {
        let data = try ContractTestSupport.fixture("profile-builder")
        let padded = data + Data(repeating: 32, count: 600_000 - data.count)
        XCTAssertNoThrow(try ProfileSnapshot.decode(padded, userID: actor))
        XCTAssertThrowsError(try SwipeJSON.envelope(padded, payload: "result")) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
        let oversized = data + Data(repeating: 32, count: 1_048_577 - data.count)
        XCTAssertThrowsError(try ProfileSnapshot.decode(oversized, userID: actor)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
    }
    func testActorPublicationAndDayBindingFailuresAreSpecific() throws {
        let data = try ContractTestSupport.fixture("profile-builder")
        _ = try ProfileSnapshot.decode(data, userID: actor)
        XCTAssertThrowsError(try ProfileSnapshot.decode(data, userID: UUID())) { XCTAssertEqual($0 as? ScreenFailure, .unauthorized) }
        for mutation in 0..<3 {
            var root = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var result = root["result"] as! [String: Any]
            if mutation == 0 { result["canSwipe"] = true }
            if mutation == 1 {
                var screens = result["screens"] as! [String: Any]
                var days = screens["days"] as! [[String: Any]]
                days[0]["day"] = 2; screens["days"] = days; result["screens"] = screens
            }
            if mutation == 2 {
                var draft = result["draft"] as! [String: Any]
                draft["photoIds"] = [actor.uuidString.lowercased(), actor.uuidString.lowercased()]
                result["draft"] = draft
            }
            root["result"] = result
            let changed = try JSONSerialization.data(withJSONObject: root)
            XCTAssertThrowsError(try ProfileSnapshot.decode(changed, userID: actor)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
        }
    }
}
