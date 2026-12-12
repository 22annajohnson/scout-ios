import XCTest
import ScoutDomain

final class SwipeContractTests: XCTestCase {
    let actorID = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    func testSharedExampleAndIndependentSecurityMutations() throws {
        let original = try ContractTestSupport.fixture("swipe-deck")
        let baseline = try SwipeDeck.decode(original, userID: actorID)
        XCTAssertEqual(baseline.candidates.count, 1)
        let mutations: [(String, String, Any, ScreenFailure)] = [
            ("profile.card", "requiredNativeState", "public", .invalidResponse),
            ("profile.card", "candidateId", actorID.uuidString.lowercased(), .invalidResponse),
            ("profile.card", "likeAction", ["kind": "navigate", "url": "https://example.com"], .invalidResponse),
            ("profile.card", "likeAction", ["kind": "submit", "operation": "boost"], .unsupported),
            ("profile.identity", "age", 17, .invalidResponse),
            ("profile.identity", "age", true, .invalidResponse),
            ("profile.vibe", "traits", [["label": "Friendly", "descriptor": "High", "value": 5.1, "accent": "mint"]], .invalidResponse)
        ]
        for (id, key, value, expected) in mutations {
            let edited = try ContractTestSupport.parameter(original, nodeID: id, key: key, value: value)
            XCTAssertThrowsError(try SwipeDeck.decode(edited, userID: actorID), key) { XCTAssertEqual($0 as? ScreenFailure, expected) }
        }
        let unknown = try ContractTestSupport.edit(original, nodeID: "profile.identity") { $0["item"] = "WebView" }
        XCTAssertThrowsError(try SwipeDeck.decode(unknown, userID: actorID)) { XCTAssertEqual($0 as? ScreenFailure, .unsupported) }
        XCTAssertThrowsError(try SwipeDeck.decode(original, userID: UUID())) { XCTAssertEqual($0 as? ScreenFailure, .unauthorized) }
    }
    func testFractionalTraitsAndOptionalBodyOrdering() throws {
        let original = try ContractTestSupport.fixture("swipe-deck")
        _ = try SwipeDeck.decode(original, userID: actorID)
        let traits = try ContractTestSupport.parameter(original, nodeID: "profile.vibe", key: "traits", value: [
            ["label": "Friendly", "descriptor": "Warm", "value": 4.8, "accent": "mint"],
            ["label": "Playful", "descriptor": "Relaxed", "value": 3.2, "accent": "violet"]
        ])
        _ = try SwipeDeck.decode(traits, userID: actorID)
        let reordered = try ContractTestSupport.edit(traits, nodeID: "profile.card") { node in
            node["components"] = Array(try XCTUnwrap(node["components"] as? [[String: Any]]).reversed())
        }
        _ = try SwipeDeck.decode(reordered, userID: actorID)
    }
    func testDetailComponentsValidateBoundsAndRemainDynamicallyComposed() throws {
        let original = try ContractTestSupport.fixture("swipe-deck")
        _ = try SwipeDeck.decode(original, userID: actorID)
        let stat: [String: Any] = ["id": "format", "label": "Format", "value": "Not shared"]
        let row: [String: Any] = ["id": "reliability", "icon": "shield", "title": "Reliability unavailable", "detail": "Attendance information is not available yet."]
        let nodes: [[String: Any]] = [
            ["item": "StatGrid", "id": "test.stats", "version": 1, "parameters": ["columns": 3, "items": [stat]], "presentation": ["secondaryForeground": "accent.cyan", "alignment": "trailing"]],
            ["item": "IconRows", "id": "test.highlights", "version": 1, "parameters": ["rows": [row]]]
        ]
        let baseline = try ContractTestSupport.edit(original, nodeID: "profile.card") { node in
            var children = try XCTUnwrap(node["components"] as? [[String: Any]])
            children.append(["item": "Stack", "id": "test.details", "version": 1, "parameters": ["spacing": "compact"], "components": nodes.reversed().map { $0 }])
            node["components"] = children
        }
        _ = try SwipeDeck.decode(baseline, userID: actorID)
        let mutations: [(String, String, Any, ScreenFailure)] = [
            ("test.stats", "columns", 2, .invalidResponse),
            ("test.stats", "columns", true, .invalidResponse),
            ("test.stats", "items", [], .invalidResponse),
            ("test.stats", "items", [stat, stat], .invalidResponse),
            ("test.stats", "items", (0..<4).map { ["id": "item\($0)", "label": "Label", "value": "Unavailable"] }, .invalidResponse),
            ("test.stats", "items", [["id": "format", "label": "Format", "value": String(repeating: "a", count: 81)]], .invalidResponse),
            ("test.highlights", "rows", [row, row], .invalidResponse),
            ("test.highlights", "rows", [["id": "r", "icon": "remote-image", "title": "Title", "detail": "Detail"]], .unsupported),
            ("test.highlights", "rows", [["id": "r", "icon": "shield", "title": "Title", "detail": String(repeating: "a", count: 241)]], .invalidResponse)
        ]
        for (id, key, value, failure) in mutations {
            let changed = try ContractTestSupport.parameter(baseline, nodeID: id, key: key, value: value)
            XCTAssertThrowsError(try SwipeDeck.decode(changed, userID: actorID), "\(id).\(key)") { XCTAssertEqual($0 as? ScreenFailure, failure) }
        }
        let action = try ContractTestSupport.parameter(baseline, nodeID: "test.highlights", key: "action", value: ["operation": "like"])
        XCTAssertThrowsError(try SwipeDeck.decode(action, userID: actorID)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
        let children = try ContractTestSupport.edit(baseline, nodeID: "test.stats") { $0["components"] = [] }
        XCTAssertThrowsError(try SwipeDeck.decode(children, userID: actorID)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
    }
    func testMatchTreeIsDynamicButCannotChangeGateOrActions() throws {
        let original = try ContractTestSupport.fixture("swipe-deck")
        let baseline = try SwipeDeck.decode(original, userID: actorID)
        XCTAssertFalse(baseline.candidates.isEmpty)
        for (node, key, value, failure) in [
            ("match.screen", "requiredNativeState", "public" as Any, ScreenFailure.invalidResponse),
            ("match.screen", "candidateId", actorID.uuidString.lowercased() as Any, .invalidResponse),
            ("match.portraits", "candidatePhotoId", UUID().uuidString.lowercased() as Any, .invalidResponse),
            ("match.sport", "leadingIcon", "external-image" as Any, .unsupported),
            ("match.header", "close", ["label": "Go", "action": ["kind": "native", "operation": "messages.open"]] as Any, .unsupported)
        ] {
            let changed = try ContractTestSupport.parameter(original, nodeID: node, key: key, value: value)
            XCTAssertThrowsError(try SwipeDeck.decode(changed, userID: actorID)) { XCTAssertEqual($0 as? ScreenFailure, failure) }
        }
        let reordered = try ContractTestSupport.edit(original, nodeID: "match.screen") { node in
            node["components"] = Array((node["components"] as! [[String: Any]]).reversed())
        }
        _ = try SwipeDeck.decode(reordered, userID: actorID)
        let trapped = try ContractTestSupport.edit(original, nodeID: "match.screen") { node in
            node["components"] = (node["components"] as! [[String: Any]]).filter { !["MatchHeader", "MatchActions"].contains($0["item"] as! String) }
        }
        XCTAssertThrowsError(try SwipeDeck.decode(trapped, userID: actorID)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
    }
    func testMatchReceiptRequiresLikeAndNonNullMatchID() throws {
        let like = SwipeMutation(candidateID: UUID(), decision: .like)
        let matchID = UUID()
        func receipt(_ mutation: SwipeMutation, status: String, id: Any) throws -> SwipeReceipt {
            let result: [String: Any] = ["userId": actorID.uuidString.lowercased(), "candidateId": mutation.candidateID.uuidString.lowercased(), "idempotencyKey": mutation.idempotencyKey.uuidString.lowercased(), "decision": mutation.decision.rawValue, "outcome": "saved", "matchStatus": status, "matchId": id]
            return try SwipeReceipt.decode(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": result]), userID: actorID, mutation: mutation)
        }
        XCTAssertEqual(try receipt(like, status: "matched", id: matchID.uuidString.lowercased()).matchID, matchID)
        XCTAssertThrowsError(try receipt(like, status: "matched", id: NSNull()))
        XCTAssertThrowsError(try receipt(like, status: "none", id: matchID.uuidString.lowercased()))
        XCTAssertThrowsError(try receipt(.init(candidateID: UUID(), decision: .pass), status: "matched", id: matchID.uuidString.lowercased()))
    }
    func testReceiptMustMatchExactActorCandidateDecisionAndRequest() throws {
        let mutation = SwipeMutation(candidateID: UUID(), decision: .like)
        let result: [String: Any] = ["userId": actorID.uuidString.lowercased(), "candidateId": mutation.candidateID.uuidString.lowercased(), "idempotencyKey": mutation.idempotencyKey.uuidString.lowercased(), "decision": "like", "outcome": "saved", "matchStatus": "none", "matchId": NSNull()]
        func data(_ result: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": result]) }
        _ = try SwipeReceipt.decode(data(result), userID: actorID, mutation: mutation)
        for key in ["candidateId", "idempotencyKey", "decision", "matchStatus"] {
            var invalid = result; invalid[key] = key.hasSuffix("Id") || key == "idempotencyKey" ? UUID().uuidString.lowercased() : "other"
            XCTAssertThrowsError(try SwipeReceipt.decode(data(invalid), userID: actorID, mutation: mutation)) { XCTAssertEqual($0 as? ScreenFailure, .invalidResponse) }
        }
    }
}
