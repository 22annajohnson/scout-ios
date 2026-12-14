import XCTest
import ScoutDomain
import ScoutData

final class SwipePendingStoreTests: XCTestCase {
    func testRadiusStaysWithQueuedDecisionAndOutOfActionJSON() throws {
        let user = UUID()
        var decision = SwipeMutation(candidateID: UUID(), decision: .like)
        decision.expandedMiles = 43
        let nearby = SwipeMutation(candidateID: UUID(), decision: .pass)
        let saved = try SwipePendingSnapshot(userID: user, mutations: [decision, nearby])
        let bytes = try JSONEncoder().encode(saved)
        XCTAssertEqual(try SwipePendingSnapshot.decode(bytes, userID: user).mutations, [decision, nearby])
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(decision)) as! [String: Any]
        XCTAssertEqual(Set(body.keys), ["candidateId", "decision", "idempotencyKey"])
        decision.expandedMiles = 63
        XCTAssertThrowsError(try SwipePendingSnapshot(userID: user, mutations: [decision]))
    }

    func testFreshKeychainStoreRestoresOnlySameActorAndEnvironment() throws {
        let user = UUID(), other = UUID()
        let url = URL(string: "http://127.0.0.1:8083/test-\(UUID().uuidString)")!
        let store = KeychainSwipePendingStore(baseURL: url)
        let decision = SwipeMutation(candidateID: UUID(), decision: .like)
        XCTAssertEqual(try store.read(userID: user), [])
        try store.write([decision], userID: user)
        defer { try? store.write([], userID: user) }
        XCTAssertEqual(try KeychainSwipePendingStore(baseURL: url).read(userID: user), [decision])
        XCTAssertEqual(try store.read(userID: other), [])
        XCTAssertEqual(try KeychainSwipePendingStore(baseURL: URL(string: "https://example.test/\(UUID())")!).read(userID: user), [])
        try store.write([], userID: user)
        XCTAssertEqual(try store.read(userID: user), [])
    }
    func testSnapshotRejectsCorruptionWrongActorAndDuplicateDecisions() throws {
        let user = UUID(), candidate = UUID()
        let decision = SwipeMutation(candidateID: candidate, decision: .pass)
        let snapshot = try SwipePendingSnapshot(userID: user, mutations: [decision])
        let bytes = try JSONEncoder().encode(snapshot)
        XCTAssertEqual(try SwipePendingSnapshot.decode(bytes, userID: user).mutations, [decision])
        XCTAssertThrowsError(try SwipePendingSnapshot.decode(bytes, userID: UUID()))
        XCTAssertThrowsError(try SwipePendingSnapshot.decode(Data("broken".utf8), userID: user))
        XCTAssertThrowsError(try SwipePendingSnapshot(userID: user, mutations: [decision, decision]))
        XCTAssertThrowsError(try SwipePendingSnapshot(userID: user, mutations: [decision, SwipeMutation(candidateID: candidate, decision: .like)]))
        XCTAssertThrowsError(try SwipePendingSnapshot(userID: user, mutations: [.init(candidateID: user, decision: .like)]))
    }
    func testQueueBoundAndVersionRejectWithoutDroppingSavedBytes() throws {
        let user = UUID()
        let mutations = (0..<100).map { _ in SwipeMutation(candidateID: UUID(), decision: .like) }
        let valid = try SwipePendingSnapshot(userID: user, mutations: mutations)
        XCTAssertEqual(try SwipePendingSnapshot.decode(JSONEncoder().encode(valid), userID: user).mutations.count, 100)
        XCTAssertThrowsError(try SwipePendingSnapshot(userID: user, mutations: mutations + [.init(candidateID: UUID(), decision: .pass)]))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(valid)) as! [String: Any]
        json["version"] = 2
        XCTAssertThrowsError(try SwipePendingSnapshot.decode(JSONSerialization.data(withJSONObject: json), userID: user))
    }
}
