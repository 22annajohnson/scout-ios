import XCTest
@testable import ScoutDomain

final class PresentationRegistryTests: XCTestCase {
    private enum Family: CaseIterable { case auth, onboarding, swipe, inbox }
    private func source(_ family: Family) throws -> [String: Any] {
        let name = switch family { case .auth: "recovery-new-password"; case .onboarding: "onboarding-v2-basics"; case .swipe: "swipe-deck"; case .inbox: "match-inbox" }
        return try JSONSerialization.jsonObject(with: ContractTestSupport.fixture(name)) as! [String: Any]
    }
    private func decode(_ object: [String: Any], family: Family, enabled: Bool) throws {
        let data = try JSONSerialization.data(withJSONObject: object)
        let user = (object["result"] as? [String: Any])?["userId"] as? String
        switch family {
        case .auth: _ = try ScreenDocument.decode(data, capability: .recovery, portable: enabled)
        case .onboarding: _ = try OnboardingSnapshot.decode(data, expectedUserID: UUID(uuidString: user!)!, capability: .onboardingPresentation, portable: enabled)
        case .swipe: _ = try SwipeDeck.decode(data, userID: UUID(uuidString: user!)!, portable: enabled)
        case .inbox: _ = try MatchInboxPage.decode(data, userID: UUID(uuidString: user!)!, portable: enabled)
        }
    }
    private func inserting(_ node: [String: Any], family: Family) throws -> [String: Any] {
        var object = try source(family)
        func change(_ document: inout [String: Any]) {
            var roots = document["components"] as! [[String: Any]]
            var children = roots[0]["components"] as! [[String: Any]]
            children.insert(node, at: 0); roots[0]["components"] = children; document["components"] = roots
        }
        if family == .auth { change(&object) }
        else {
            var result = object["result"] as! [String: Any]
            if family == .swipe {
                var candidates = result["candidates"] as! [[String: Any]]
                var screen = candidates[0]["screen"] as! [String: Any]; change(&screen)
                candidates[0]["screen"] = screen; result["candidates"] = candidates
            } else {
                var screen = result["screen"] as! [String: Any]; change(&screen); result["screen"] = screen
            }
            object["result"] = result
        }
        return object
    }
    private func node(_ item: String, _ parameters: [String: Any], children: [[String: Any]]? = nil) -> [String: Any] {
        var value: [String: Any] = ["item": item, "id": "registry.example", "version": 1, "parameters": parameters]
        if let children { value["components"] = children }
        return value
    }
    private var notice: [String: Any] { node("AuthNotice", ["title": "Updates", "detail": "Supplied by the backend", "tone": "info"]) }
    func testEveryPortableLeafIsAcceptedInEveryNegotiatedBody() throws {
        let samples = [
            node("Text", ["text": "A shared heading", "role": "display"]),
            node("AuthIntroduction", ["eyebrow": "", "title": "Welcome", "detail": "Backend copy"]), notice,
            node("AuthProgress", ["label": "Progress", "accessibilityLabel": "One of three", "current": 1, "total": 3]),
            node("StatGrid", ["columns": 3, "items": [["id": "example", "label": "Matches", "value": "2"]]]),
            node("IconRows", ["rows": [["id": "example", "icon": "shield", "title": "A highlight", "detail": "Supplied detail"]]]),
            node("ProfileIdentity", ["name": "Example", "age": 28, "sportLabel": "Pickleball"]),
            node("MatchVibe", ["eyebrow": "VIBE", "title": "Example", "detail": "Illustrative", "traits": []])
        ]
        for family in Family.allCases {
            try decode(source(family), family: family, enabled: false)
            try decode(source(family), family: family, enabled: true)
            for sample in samples { XCTAssertNoThrow(try decode(inserting(sample, family: family), family: family, enabled: true), "\(family): \(sample["item"]!)") }
        }
    }
    func testNestedStackAliasesPreserveOrderingAndContextualMessagesRows() throws {
        var original = try source(.inbox)
        var result = original["result"] as! [String: Any]
        var screen = result["screen"] as! [String: Any]
        var roots = screen["components"] as! [[String: Any]]
        let existing = roots[0]["components"] as! [[String: Any]]
        let rows = existing.filter { $0["item"] as? String == "MatchRow" }
        for alias in ["Stack", "AuthStack"] {
            roots[0]["components"] = [node(alias, ["spacing": "spacious", "leadingIcon": "play"], children: [notice] + rows.reversed())]
            screen["components"] = roots; result["screen"] = screen; original["result"] = result
            // Give container a distinct ID from its independently authored child.
            var containers = roots[0]["components"] as! [[String: Any]]; containers[0]["id"] = "registry.container"
            roots[0]["components"] = containers; screen["components"] = roots; result["screen"] = screen; original["result"] = result
            XCTAssertNoThrow(try decode(original, family: .inbox, enabled: true))
            XCTAssertThrowsError(try decode(original, family: .inbox, enabled: false))
        }
    }
    func testSharedContainersRetainBoundsAndCannotSmuggleCredentialFields() throws {
        for family in Family.allCases {
            var child = notice
            var deep = child
            for index in 0..<6 {
                deep = node("Stack", ["spacing": "regular"], children: [deep])
                deep["id"] = "depth.\(index)"
            }
            XCTAssertThrowsError(try decode(inserting(deep, family: family), family: family, enabled: true)) {
                XCTAssertEqual($0 as? ScreenFailure, .invalidResponse)
            }
            var duplicate = node("Stack", ["spacing": "regular"], children: [child, child])
            duplicate["id"] = "unique.container"
            XCTAssertThrowsError(try decode(inserting(duplicate, family: family), family: family, enabled: true)) {
                XCTAssertEqual($0 as? ScreenFailure, .invalidResponse)
            }
            child["id"] = "valid.child"
            let oversized = node("Stack", ["spacing": "regular"], children: Array(repeating: child, count: 13))
            XCTAssertThrowsError(try decode(inserting(oversized, family: family), family: family, enabled: true)) {
                XCTAssertEqual($0 as? ScreenFailure, .invalidResponse)
            }
        }
        let field = node("AuthField", ["field": "password", "label": "Password", "placeholder": "", "helper": ""])
        var stack = node("AuthStack", ["spacing": "regular"], children: [field]); stack["id"] = "credential.container"
        XCTAssertThrowsError(try decode(inserting(stack, family: .inbox), family: .inbox, enabled: true)) {
            XCTAssertEqual($0 as? ScreenFailure, .unsupported)
        }
    }

    func testMalformedPortableNodesAndForeignActionsStillFailClosed() throws {
        for family in Family.allCases {
            var invalidID = notice; invalidID["id"] = "UppercaseStart"
            XCTAssertThrowsError(try decode(inserting(invalidID, family: family), family: family, enabled: true)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
            var extraAction = notice
            var p = extraAction["parameters"] as! [String: Any]; p["action"] = ["kind": "native", "operation": "auth.signOut"]
            extraAction["parameters"] = p
            XCTAssertThrowsError(try decode(inserting(extraAction, family: family), family: family, enabled: true)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
            let invalidProgress = node("AuthProgress", ["label": "Progress", "accessibilityLabel": "Invalid", "current": 4, "total": 3])
            XCTAssertThrowsError(try decode(inserting(invalidProgress, family: family), family: family, enabled: true)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
            XCTAssertThrowsError(try decode(inserting(node("UninstalledCarousel", [:]), family: family), family: family, enabled: true)) { XCTAssertEqual($0 as? ScreenFailure, .unsupported) }
        }
        XCTAssertThrowsError(try decode(inserting(node("AuthField", ["field": "password", "label": "Password", "placeholder": "", "helper": ""]), family: .inbox), family: .inbox, enabled: true)) { XCTAssertEqual($0 as? ScreenFailure, .unsupported) }
    }
}
