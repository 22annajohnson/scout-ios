import XCTest
@testable import ScoutDomain

final class OnboardingContractTests: XCTestCase {
    private let actorID = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
    private func node(_ item: String, _ id: String, _ parameters: [String: Any], children: [[String: Any]]? = nil) -> [String: Any] {
        var value: [String: Any] = ["item": item, "id": id, "version": 1, "parameters": parameters]
        if let children { value["components"] = children }; return value
    }
    private func envelope() -> [String: Any] {
        let fields = [node("ProfileField", "age", ["field": "age", "label": "Age", "placeholder": "", "helper": ""]),
                      node("ProfileField", "name", ["field": "firstName", "label": "Name", "placeholder": "", "helper": ""])]
        let form = node("ProfileForm", "basics", ["mode": "basics"], children: fields)
        let stack = node("AuthStack", "group", ["spacing": "compact"], children: [form])
        let footer = node("OnboardingActions", "actions", ["placement": "footer", "primary": ["label": "Next", "action": ["kind": "submit", "operation": "saveBasics"]]])
        let screen: [String: Any] = ["version": 1, "requestId": "screen", "template": ["id": "different_layout", "revision": 4],
                                    "components": [node("OnboardingScreen", "root", ["screenId": "basics", "requiredNativeState": "sessionVerified"], children: [stack, footer])]]
        return ["version": 1, "requestId": "request", "result": ["userId": actorID.uuidString.lowercased(), "revision": 1,
                "currentStep": "basics", "reachedStep": "basics", "completed": false,
                "firstName": NSNull(), "age": NSNull(), "sportId": NSNull(), "latitude": NSNull(), "longitude": NSNull(), "photoId": NSNull(),
                "locationStatus": "unset", "photoStatus": "unset", "screen": screen]]
    }
    private func data(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: value) }

    func testPinnedCanonicalExamplesDecodeAndPreserveSavedPhoto() throws {
        let expected = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
        for name in ["onboarding-basics", "onboarding-sport-choice", "onboarding-saved-photo"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json"))
            let snapshot = try OnboardingSnapshot.decode(Data(contentsOf: url), expectedUserID: expected)
            XCTAssertEqual(snapshot.userID, expected)
            XCTAssertTrue(snapshot.screen.requiresVerifiedSession)
            if name == "onboarding-saved-photo" {
                XCTAssertEqual(snapshot.photoStatus, .saved); XCTAssertNotNil(snapshot.photoID)
                XCTAssertFalse(snapshot.completed)
            }
        }
    }

    func testNestedReorderedProfileFieldsAndExplicitFooterDecodeWithoutTemplateDispatch() throws {
        let decoded = try OnboardingSnapshot.decode(data(envelope()), expectedUserID: actorID)
        XCTAssertEqual(decoded.currentStep, .basics)
        XCTAssertTrue(decoded.screen.root.children[1].isFooter)
        XCTAssertFalse(decoded.screen.permitsRendering(sessionVerified: false))
        XCTAssertTrue(decoded.screen.permitsRendering(sessionVerified: true))
        guard case .profileField(.age, _, _, _) = decoded.screen.root.children[0].children[0].children[0].content else { return XCTFail("Ordering must be preserved") }
    }
    func testIndependentResponseMutationsRejectTheirIntendedBoundary() throws {
        let mutations: [(String, (inout [String: Any]) -> Void, ScreenFailure)] = [
            ("other account", { $0["userId"] = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb" }, .unauthorized),
            ("boolean revision", { $0["revision"] = true }, .invalidResponse),
            ("missing nullable field", { $0.removeValue(forKey: "photoId") }, .invalidResponse),
            ("unsaved coordinates", { $0["latitude"] = 40; $0["longitude"] = -73 }, .invalidResponse),
            ("saved photo without identifier", { $0["photoStatus"] = "saved" }, .invalidResponse),
            ("premature completion", { $0["completed"] = true }, .invalidResponse),
            ("forward step beyond progress", { $0["currentStep"] = "photo" }, .invalidResponse),
            ("credential field", { $0["password"] = "must never appear" }, .invalidResponse)
        ]
        _ = try OnboardingSnapshot.decode(data(envelope()), expectedUserID: actorID)
        for (name, mutate, expected) in mutations {
            var value = envelope(); var result = value["result"] as! [String: Any]
            mutate(&result); value["result"] = result
            XCTAssertThrowsError(try OnboardingSnapshot.decode(data(value), expectedUserID: actorID), name) { XCTAssertEqual($0 as? ScreenFailure, expected, name) }
        }
    }
    func testOnboardingCannotBeDecodedUnderAnAuthCapability() throws {
        let result = envelope()["result"] as! [String: Any]
        let screen = result["screen"] as! [String: Any]
        XCTAssertThrowsError(try ScreenDocument.decode(data(screen), capability: .recovery)) { XCTAssertEqual($0 as? ScreenFailure, .unsupported) }
    }
    func testUploadReceiptRejectsAnotherAccountAndRetainsRevision() throws {
        let receipt: [String: Any] = ["version": 1, "requestId": "photo", "result": ["userId": actorID.uuidString.lowercased(), "photoId": "cccccccc-cccc-cccc-cccc-cccccccccccc", "revision": 8]]
        XCTAssertEqual(try OnboardingPhotoReceipt.decode(data(receipt), expectedUserID: actorID).revision, 8)
        XCTAssertThrowsError(try OnboardingPhotoReceipt.decode(data(receipt), expectedUserID: UUID())) { XCTAssertEqual($0 as? ScreenFailure, .unauthorized) }
    }
}
