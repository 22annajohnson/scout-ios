import XCTest
import ScoutDomain
@testable import ScoutFeatures

@MainActor final class SwipeModelTests: XCTestCase {
    private let userID = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    func testRetryPreservesEmptyLayoutAndRejectsDuplicateRequests() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"))
        await provider.offerRadius()
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        model.declineExpansion()
        await provider.pauseReload()
        let request = Task { await model.retry() }
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        XCTAssertEqual(model.phase, .loading)
        XCTAssertEqual(model.displayedPhase, .ready)
        await model.retry()
        let count = await provider.loads
        XCTAssertEqual(count, 3)
        await provider.resume()
        await request.value
        XCTAssertNil(model.retryPhase)
        XCTAssertEqual(model.expansionMiles, 62)
        model.clear()
    }

    func testRadiusIsSavedOnlyWithConsentAndReloadsNormalDeck() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"))
        await provider.offerRadius()
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        model.declineExpansion()
        await model.changeRadius(miles: 40) { _ in XCTFail("Declined") }
        await model.retry()
        await model.changeRadius(miles: 10) { _ in XCTFail("Not a wider radius") }
        await model.changeRadius(miles: 40) { _ in throw ScreenFailure.unavailable }
        XCTAssertNotNil(model.radiusError)
        XCTAssertEqual(model.savedMiles, 12)
        XCTAssertEqual(model.expansionMiles, 62)
        await model.changeRadius(miles: 40) { miles in await provider.setRadius(miles) }
        XCTAssertEqual(model.savedMiles, 40)
        XCTAssertEqual(model.previousMiles, 12)
        XCTAssertNotNil(model.current)
        XCTAssertNil(model.radiusError)
        await model.changeRadius(miles: 12) { miles in await provider.setRadius(miles) }
        XCTAssertNil(model.current)
        XCTAssertEqual(model.savedMiles, 12)
        XCTAssertNil(model.previousMiles)
        model.clear()
    }

    func testProfileRejectionRestoresCardAndRetainsExactDecisionUntilPublicationRetry() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), profileRequired: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let card = try XCTUnwrap(model.current?.id)
        await model.decide(.like)
        let pending = try XCTUnwrap(model.pending)
        await model.finishExit(candidateID: card)
        for _ in 0..<1000 { if model.needsProfile { break }; await Task.yield() }
        XCTAssertTrue(model.needsProfile)
        XCTAssertFalse(model.unauthorized)
        XCTAssertEqual(model.current?.id, card)
        XCTAssertFalse(model.canDecide)
        XCTAssertFalse(model.canDiscardPending)
        XCTAssertEqual(model.pending, pending)
        await model.retry()
        for _ in 0..<1000 { if model.outbox.isEmpty { break }; await Task.yield() }
        XCTAssertTrue(model.outbox.isEmpty)
        XCTAssertFalse(model.needsProfile)
        let calls = await provider.submissions
        XCTAssertEqual(calls, [pending, pending])
        model.clear()
    }
    func testFailureAdvancesCardButRetainsExactDurableRetry() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"))
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let card = try XCTUnwrap(model.current?.id)
        await model.decide(.like)
        XCTAssertEqual(model.phase, .exiting(.like))
        let pending = try XCTUnwrap(model.pending)
        XCTAssertEqual(try provider.pendingStore.read(userID: userID), [pending])
        await model.finishExit(candidateID: card)
        for _ in 0..<1000 { if model.outboxMessage != nil { break }; await Task.yield() }
        XCTAssertNil(model.current)
        XCTAssertNotNil(model.outboxMessage)
        XCTAssertEqual(model.pending, pending)
        await model.retry()
        for _ in 0..<1000 { if model.outbox.isEmpty { break }; await Task.yield() }
        XCTAssertEqual(model.outbox, [])
        XCTAssertEqual(try provider.pendingStore.read(userID: userID), [])
        let submissions = await provider.submissions
        XCTAssertEqual(submissions, [pending, pending])
    }
    func testClearBeforeScheduledWorkerRunsCannotSetSendingOrSubmit() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), paused: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        await model.decide(.like)
        model.clear()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertFalse(model.sending)
        XCTAssertEqual(model.phase, .idle)
        let submissions = await provider.submissions
        XCTAssertTrue(submissions.isEmpty)
    }
    func testAccountClearInvalidatesSuspendedReceiptButKeepsDurableDecision() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), paused: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        await model.decide(.pass)
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        guard await provider.waiting else { return XCTFail("Submission did not reach paused provider") }
        XCTAssertEqual(model.phase, .exiting(.pass))
        let pending = try XCTUnwrap(model.pending)
        model.clear()
        await provider.resume()
        for _ in 0..<10 { await Task.yield() }
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNil(model.current)
        XCTAssertNil(model.pending)
        XCTAssertTrue(model.photos.isEmpty)
        XCTAssertEqual(try provider.pendingStore.read(userID: userID), [pending])
        let count = await provider.submissions.count
        XCTAssertEqual(count, 1)
    }
    func testFreshModelRestoresOutboxAndNeverReshowsPendingCard() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), paused: true)
        let first = SwipeModel(provider: provider)
        await first.load(userID: userID)
        await first.decide(.like)
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        let pending = try XCTUnwrap(first.pending)
        first.clear(); await provider.resume()
        for _ in 0..<10 { await Task.yield() }
        let second = SwipeModel(provider: provider)
        await second.load(userID: userID)
        XCTAssertNil(second.current)
        XCTAssertEqual(second.pending, pending)
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        await provider.resume()
        for _ in 0..<1000 { if second.outbox.isEmpty { break }; await Task.yield() }
        XCTAssertTrue(second.outbox.isEmpty)
    }
    func testMultipleChoicesRemainSerialWhileAnimationAdvances() async throws {
        let data = try twoCandidates()
        let provider = SwipeTestProvider(data: data, paused: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let first = try XCTUnwrap(model.current?.id)
        await model.decide(.pass)
        await model.finishExit(candidateID: first)
        XCTAssertTrue(model.canDecide)
        await model.decide(.like)
        XCTAssertEqual(model.outbox.count, 2)
        let expected = model.outbox
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        let initial = await provider.submissions
        XCTAssertEqual(initial, [expected[0]])
        await provider.resume()
        for _ in 0..<1000 { if await provider.submissions.count == 2 { break }; await Task.yield() }
        XCTAssertEqual(model.outbox, [expected[1]])
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        await provider.resume()
        for _ in 0..<1000 { if model.outbox.isEmpty { break }; await Task.yield() }
        let submitted = await provider.submissions
        XCTAssertEqual(submitted, expected)
        XCTAssertTrue(model.outbox.isEmpty)
    }
    private func twoCandidates() throws -> Data {
        let data = try ContractTestSupport.fixture("swipe-deck")
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var result = object["result"] as! [String: Any]
        var candidates = result["candidates"] as! [[String: Any]]
        let originalID = candidates[0]["candidateId"] as! String
        let secondJSON = String(data: try JSONSerialization.data(withJSONObject: candidates[0]), encoding: .utf8)!
            .replacingOccurrences(of: originalID, with: "20000000-0000-4000-8000-000000000002")
        candidates.append(try JSONSerialization.jsonObject(with: Data(secondJSON.utf8)) as! [String: Any])
        result["candidates"] = candidates; object["result"] = result
        return try JSONSerialization.data(withJSONObject: object)
    }
    func testTerminalRejectionRequiresExplicitDiscard() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), terminal: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        await model.decide(.pass)
        let pending = try XCTUnwrap(model.pending)
        for _ in 0..<1000 { if model.canDiscardPending { break }; await Task.yield() }
        XCTAssertTrue(model.canDiscardPending)
        XCTAssertEqual(try provider.pendingStore.read(userID: userID), [pending])
        model.discardRejectedDecision()
        XCTAssertTrue(model.outbox.isEmpty)
        XCTAssertEqual(try provider.pendingStore.read(userID: userID), [])
    }
    func testLocalWriteFailureNeverMovesCardOrSubmits() async throws {
        let storage = PreviewPendingStore(failOnWrite: 1)
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), storage: storage)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        let original = model.current?.id
        await model.decide(.like)
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.current?.id, original)
        XCTAssertTrue(model.outbox.isEmpty)
        XCTAssertNotNil(model.message)
        let calls = await provider.submissions
        XCTAssertTrue(calls.isEmpty)
    }
    func testAcknowledgementWriteFailureRetainsSameKeyForSafeReplay() async throws {
        let storage = PreviewPendingStore(failOnWrite: 2)
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), storage: storage, failFirst: false)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        await model.decide(.like)
        let mutation = try XCTUnwrap(model.pending)
        for _ in 0..<1000 { if model.outboxMessage != nil { break }; await Task.yield() }
        XCTAssertEqual(model.outbox, [mutation])
        XCTAssertEqual(try storage.read(userID: userID), [mutation])
        await model.retry()
        for _ in 0..<1000 { if model.outbox.isEmpty { break }; await Task.yield() }
        let calls = await provider.submissions
        XCTAssertEqual(calls, [mutation, mutation])
        XCTAssertTrue(model.outbox.isEmpty)
    }
    func testPreloadedMatchNeverCelebratesUntilExactReceipt() async throws {
        let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), paused: true, matched: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        XCTAssertNil(model.confirmedMatch)
        let candidateID = try XCTUnwrap(model.current?.id)
        await model.decide(.like)
        XCTAssertNil(model.confirmedMatch)
        await model.finishExit(candidateID: candidateID)
        XCTAssertNil(model.confirmedMatch)
        for _ in 0..<1000 { if await provider.waiting { break }; await Task.yield() }
        await provider.resume()
        for _ in 0..<1000 { if model.confirmedMatch != nil { break }; await Task.yield() }
        XCTAssertEqual(model.confirmedMatch?.candidate.id, candidateID)
        XCTAssertTrue(model.outbox.isEmpty)
        model.dismissMatch()
        XCTAssertNil(model.confirmedMatch)
    }
    func testFreshReceiptCannotCelebrateAcknowledgedOrWrongParticipantDetail() async throws {
        for wrongPeer in [false, true] {
            let provider = try SwipeTestProvider(data: ContractTestSupport.fixture("swipe-deck"), failFirst: false, matched: true, celebrationPending: wrongPeer, wrongMatchPeer: wrongPeer)
            let model = SwipeModel(provider: provider)
            await model.load(userID: userID)
            await model.decide(.like)
            for _ in 0..<1000 { await Task.yield() }
            XCTAssertTrue(model.outbox.isEmpty)
            XCTAssertNil(model.confirmedMatch)
            model.clear()
        }
    }
    func testRestoredMatchedReceiptNeverShowsCelebrationEvenWithCandidateContext() async throws {
        let data = try ContractTestSupport.fixture("swipe-deck")
        let candidate = try SwipeDeck.decode(data, userID: userID).candidates[0]
        let storage = PreviewPendingStore()
        try storage.write([SwipeMutation(candidateID: candidate.id, decision: .like)], userID: userID)
        let provider = SwipeTestProvider(data: data, storage: storage, failFirst: false, matched: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: userID)
        for _ in 0..<1000 { if model.outbox.isEmpty { break }; await Task.yield() }
        XCTAssertTrue(model.outbox.isEmpty)
        XCTAssertNil(model.confirmedMatch)
        XCTAssertTrue(model.restoredMatchNotice)
    }
    func testPhotoCacheIncludesCandidateIdentity() async throws {
        let original = try ContractTestSupport.fixture("swipe-deck")
        var object = try JSONSerialization.jsonObject(with: original) as! [String: Any]
        var result = object["result"] as! [String: Any]
        var candidates = result["candidates"] as! [[String: Any]]
        var second = candidates[0]
        let secondID = "20000000-0000-4000-8000-000000000002"
        second["candidateId"] = secondID
        var match = second["matchPresentation"] as! [String: Any]
        var matchRoot = (match["components"] as! [[String: Any]])[0]
        var matchParameters = matchRoot["parameters"] as! [String: Any]; matchParameters["candidateId"] = secondID
        matchRoot["parameters"] = matchParameters; match["components"] = [matchRoot]; second["matchPresentation"] = match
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
private actor SwipeTestProvider: SwipeProviding, MatchInboxProviding {
    nonisolated let pendingStore: any SwipePendingStoring
    let data: Data
    let paused: Bool
    let failFirst: Bool
    let matched: Bool
    let celebrationPending: Bool
    let wrongMatchPeer: Bool
    let terminal: Bool
    let profileRequired: Bool
    var submissions: [SwipeMutation] = []
    var loads = 0
    private var holdReload = false
    func pauseReload() { holdReload = true }
    var radius = 12
    func offerRadius() { loads = 1 }
    func setRadius(_ miles: Int) { radius = miles }
    var waiting = false
    var continuation: CheckedContinuation<Void, Never>?
    init(data: Data, paused: Bool = false, storage: PreviewPendingStore = PreviewPendingStore(), failFirst: Bool = true, matched: Bool = false, terminal: Bool = false, celebrationPending: Bool = true, wrongMatchPeer: Bool = false, profileRequired: Bool = false) {
        self.profileRequired = profileRequired
        self.data = data; self.paused = paused; self.pendingStore = storage; self.failFirst = failFirst; self.matched = matched; self.terminal = terminal; self.celebrationPending = celebrationPending; self.wrongMatchPeer = wrongMatchPeer
    }
    func load(userID: UUID) async throws -> SwipeDeck {
        loads += 1
        if holdReload {
            holdReload = false
            await withCheckedContinuation { continuation = $0; waiting = true }
        }
        if loads == 1 || radius > 12 { return try SwipeDeck.decode(data, userID: userID).offeringExpansion(nil, saved: String(radius)) }
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var result = object["result"] as! [String: Any]; result["candidates"] = []; object["result"] = result
        return try SwipeDeck.decode(JSONSerialization.data(withJSONObject: object), userID: userID).offeringExpansion("62", saved: "12")
    }
    func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        submissions.append(mutation)
        if paused { await withCheckedContinuation { continuation = $0; waiting = true } }
        else if failFirst && submissions.count == 1 {
            if profileRequired {
                throw try SwipeServiceError.decode(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "error": ["code": "profile_required", "message": "Complete your profile", "retryable": false]]))
            }
            if terminal {
                throw try SwipeServiceError.decode(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "error": ["code": "candidate_unavailable", "message": "Player unavailable", "retryable": false]]))
            }
            throw ScreenFailure.unavailable
        }
        let result: [String: Any] = ["userId": userID.uuidString.lowercased(), "candidateId": mutation.candidateID.uuidString.lowercased(), "idempotencyKey": mutation.idempotencyKey.uuidString.lowercased(), "decision": mutation.decision.rawValue, "outcome": "saved", "matchStatus": matched ? "matched" : "none", "matchId": matched ? "50000000-0000-4000-8000-000000000001" : NSNull()]
        return try SwipeReceipt.decode(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": result]), userID: userID, mutation: mutation)
    }
    func matches(userID: UUID, cursor: UUID?, focus: UUID?) async throws -> MatchInboxPage { try MatchInboxPage.decode(InboxTestPayload.page(user: userID), userID: userID) }
    func match(_ matchID: UUID, userID: UUID) async throws -> MatchEvent {
        var event = InboxTestPayload.event(peer: wrongMatchPeer ? UUID() : submissions.last!.candidateID, celebration: true)
        event["celebrationPending"] = celebrationPending
        return try MatchEvent.decodeDetail(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "result": ["userId": userID.uuidString.lowercased(), "event": event]]), userID: userID, matchID: matchID)
    }
    func acknowledge(_ eventID: UUID, kind: MatchAcknowledgment, userID: UUID) async throws {}
    func matchPhoto(_ photoID: UUID, matchID: UUID, userID: UUID) async throws -> Data { throw ScreenFailure.unavailable }
    func resume() { continuation?.resume(); continuation = nil; waiting = false }
    func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data { Data(candidateID.uuidString.utf8) }
}

private final class PreviewPendingStore: SwipePendingStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UUID: [SwipeMutation]] = [:]
    private var writes = 0
    private let failOnWrite: Int?
    init(failOnWrite: Int? = nil) { self.failOnWrite = failOnWrite }
    func read(userID: UUID) throws -> [SwipeMutation] { lock.lock(); defer { lock.unlock() }; return values[userID] ?? [] }
    func write(_ mutations: [SwipeMutation], userID: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        writes += 1
        if writes == failOnWrite { throw SwipePendingStorageFailure.unavailable }
        values[userID] = try SwipePendingSnapshot(userID: userID, mutations: mutations).mutations
    }
}
