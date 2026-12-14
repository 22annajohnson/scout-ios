import XCTest
@testable import ScoutDomain

final class ProfileMutationTests: XCTestCase {
    private let key = UUID(uuidString: "12345678-abcd-4abc-8abc-123456789abc")!
    private func object(_ change: ProfileMutation.Change) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: ProfileMutation(idempotencyKey: key, expectedRevision: 7, change: change).encoded()) as? [String: Any])
    }
    func testLocationSendsExactWholeMiles() throws {
        for miles in 1...62 {
            let command = try object(.location(.init(latitude: 40.76, longitude: -73.98, radiusMiles: miles)))
            let location = try XCTUnwrap(command["location"] as? [String: Any])
            XCTAssertEqual(Set(location.keys), ["latitude", "longitude", "radiusMiles"])
            XCTAssertEqual(location["radiusMiles"] as? Int, miles)
        }
    }

    func testClearedPrivateFieldsAreExplicitNullRatherThanMissing() throws {
        let game = try object(.game(skill: nil, intensity: nil, intents: []))
        XCTAssertTrue(game["skill"] is NSNull)
        XCTAssertTrue(game["intensity"] is NSNull)
        XCTAssertTrue(try object(.location(nil))["location"] is NSNull)
        XCTAssertTrue(try object(.availability(nil))["availability"] is NSNull)
    }
    func testFrozenRetryRetainsExactBytesKeyAndRevision() throws {
        let mutation = ProfileMutation(idempotencyKey: key, expectedRevision: 7, change: .photosBio(photoIds: [key], bio: "A private draft"))
        XCTAssertEqual(try mutation.encoded(), try mutation.encoded())
        let body = try object(.photosBio(photoIds: [key], bio: "A private draft"))
        XCTAssertEqual(body["idempotencyKey"] as? String, key.uuidString.lowercased())
        XCTAssertEqual(body["photoIds"] as? [String], [key.uuidString.lowercased()])
        XCTAssertEqual(body["expectedRevision"] as? Int, 7)
        XCTAssertNil(body["userId"])
    }
    func testSectionSaveCannotImplicitlyPublishOrSendUnrelatedFields() throws {
        let body = try object(.basics(firstName: "Anna", age: 28))
        XCTAssertEqual(body["operation"] as? String, "saveBasics")
        XCTAssertEqual(Set(body.keys), ["idempotencyKey", "expectedRevision", "operation", "firstName", "age", "sportId"])
        let publish = try object(.publish)
        XCTAssertEqual(publish["operation"] as? String, "publish")
        XCTAssertEqual(Set(publish.keys), ["idempotencyKey", "expectedRevision", "operation"])
    }
}
