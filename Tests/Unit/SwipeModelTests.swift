import XCTest
import ScoutDomain
@testable import ScoutFeatures

@MainActor final class SwipeModelTests: XCTestCase {
    private let userID = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    func testFailureRetainsCardAndSameKeyUntilReceiptThenExit() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"))
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let card = try XCTUnwrap(model.current?.id)
        await model.decide(.like)
        XCTAssertEqual(model.phase, .failed)
        XCTAssertEqual(model.current?.id, card)
        let pending = try XCTUnwrap(model.pending)
        await model.decide(.pass)
        XCTAssertEqual(model.pending, pending)
        await model.retry()
        XCTAssertEqual(model.phase, .saved(.like))
        XCTAssertEqual(model.current?.id, card)
        XCTAssertFalse(model.canDecide)
        await model.decide(.pass)
        let submissions = await provider.submissions
        XCTAssertEqual(submissions, [pending, pending])
        await model.finishExit(candidateID: card)
        XCTAssertNil(model.current)
        XCTAssertEqual(model.phase, .ready)
    }
    func testAccountClearInvalidatesSuspendedReceiptAndPrivateData() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), paused: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let send = Task { await model.decide(.pass) }
        for _ in 0..<1000 {
            if await provider.waiting { break }
            await Task.yield()
        }
        guard await provider.waiting else { send.cancel(); return XCTFail("Submission did not reach the paused provider") }
        XCTAssertEqual(model.phase, .submitting)
        await model.decide(.like)
        model.clear()
        await provider.resume()
        await send.value
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.current)
        XCTAssertNil(model.pending)
        XCTAssertTrue(model.photos.isEmpty)
        let count = await provider.submissions.count
        XCTAssertEqual(count, 1)
    }
    func testPhotoCacheIncludesCandidateIdentity() async throws {
        let original = try ContractTestSupport.fixture("swipe-deck")
        var object = try JSONSerialization.jsonObject(with: original) as! [String: Any]
        var result = object["result"] as! [String: Any]
        var candidates = result["candidates"] as! [[String: Any]]
        var second = candidates[0]
        let secondID = "20000000-0000-4000-8000-000000000002"
        second["candidateId"] = secondID
        var screen = second["screen"] as! [String: Any]
        var root = (screen["components"] as! [[String: Any]])[0]
        var parameters = root["parameters"] as! [String: Any]; parameters["candidateId"] = secondID; root["parameters"] = parameters
        screen["components"] = [root]; second["screen"] = screen
        candidates.append(second); result["candidates"] = candidates; object["result"] = result
        let provider = SwipeTestProvider(data: try JSONSerialization.data(withJSONObject: object))
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let first = try XCTUnwrap(model.current)
        guard case .gallery(let photos, _) = first.root.children[0].content else { return XCTFail("Expected gallery in shared example") }
        let photo = try XCTUnwrap(photos.first)
        await model.photo(photo, candidateID: first.id)
        await model.photo(photo, candidateID: UUID(uuidString: secondID)!)
        XCTAssertNotEqual(model.imageData(photoID: photo.id, candidateID: first.id), model.imageData(photoID: photo.id, candidateID: UUID(uuidString: secondID)!))
        XCTAssertEqual(model.photos.count, 2)
    }

}
private actor SwipeTestProvider: SwipeProviding {
    let data: Data
    let paused: Bool
    var submissions: [SwipeMutation] = []
    var loads = 0
    var waiting = false
    var continuation: CheckedContinuation<Void, Never>?
    init(data: Data, paused: Bool = false) { self.data = data; self.paused = paused }
    func load(userID: UUID) async throws -> SwipeDeck {
        loads += 1
        if loads == 1 { return try SwipeDeck.decode(data, userID: userID) }
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var result = object["result"] as! [String: Any]; result["candidates"] = []; object["result"] = result
        return try SwipeDeck.decode(JSONSerialization.data(withJSONObject: object), userID: userID)
    }
    func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        submissions.append(mutation)
        if paused { await withCheckedContinuation { continuation = $0; waiting = true } }
        else if submissions.count == 1 { throw ScreenFailure.unavailable }
        let result: [String: Any] = ["userId": userID.uuidString.lowercased(), "candidateId": mutation.candidateID.uuidString.lowercased(), "idempotencyKey": mutation.idempotencyKey.uuidString.lowercased(), "decision": mutation.decision.rawValue, "outcome": "saved", "matchStatus": "notSupported"]
        return try SwipeReceipt.decode(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": result]), userID: userID, mutation: mutation)
    }
    func resume() { continuation?.resume(); continuation = nil }
    func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data { Data(candidateID.uuidString.utf8) }
}
