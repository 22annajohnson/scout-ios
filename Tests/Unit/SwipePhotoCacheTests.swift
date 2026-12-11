import XCTest
import ScoutDomain
@testable import ScoutFeatures

@MainActor final class SwipePhotoCacheTests: XCTestCase {
    private let actor = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    private func selected(_ model: SwipeModel) throws -> (UUID, SwipePhoto) {
        let card = try XCTUnwrap(model.current)
        guard case .gallery(let photos, _) = card.root.children[0].content else { throw ScreenFailure.invalidResponse }
        return (card.id, try XCTUnwrap(photos.first))
    }
    func testQueuedPhotoDoesNotStartProviderAfterImmediateClear() async throws {
        let provider = try PhotoCacheProvider()
        let model = SwipeModel(provider: provider)
        await model.load(userID: actor)
        let (id, photo) = try selected(model)
        let request = Task { await model.photo(photo, candidateID: id) }
        let clear = Task { model.clear() }
        await clear.value; await request.value
        let calls = await provider.calls
        XCTAssertEqual(calls, 0)
        XCTAssertTrue(model.photos.isEmpty)
    }
    func testConcurrentViewsShareDownloadEvenWhenOneViewDisappears() async throws {
        let provider = try PhotoCacheProvider(paused: true, stableCandidate: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: actor)
        let (id, photo) = try selected(model)
        let first = Task { await model.photo(photo, candidateID: id) }
        await waitForCalls(1, provider)
        let second = Task { await model.photo(photo, candidateID: id) }
        for _ in 0..<10 { await Task.yield() }
        first.cancel()
        await provider.resume(1)
        await first.value; await second.value
        XCTAssertNotNil(model.imageData(photoID: photo.id, candidateID: id))
        await model.photo(photo, candidateID: id)
        await model.photo(photo, candidateID: UUID())
        let calls = await provider.calls
        XCTAssertEqual(calls, 1)
        let cancelled = await provider.cancelled
        XCTAssertTrue(cancelled.isEmpty, "A disappearing view must not cancel the shared download")
    }
    func testAccountSwitchRejectsLateImageAndDoesNotRemoveNewFlight() async throws {
        let provider = try PhotoCacheProvider(paused: true, stableCandidate: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: actor)
        let (oldID, oldPhoto) = try selected(model)
        let old = Task { await model.photo(oldPhoto, candidateID: oldID) }
        await waitForCalls(1, provider)
        model.clear()
        await model.load(userID: UUID())
        let (newID, newPhoto) = try selected(model)
        let new = Task { await model.photo(newPhoto, candidateID: newID) }
        await waitForCalls(2, provider)
        await provider.resume(1); await old.value
        XCTAssertTrue(model.photos.isEmpty)
        let cancelled = await provider.cancelled
        XCTAssertEqual(cancelled, [1], "Account changes cancel obsolete network work")
        await provider.resume(2); await new.value
        XCTAssertEqual(oldID, newID)
        XCTAssertEqual(model.imageData(photoID: newPhoto.id, candidateID: newID), Data(repeating: 2, count: 8))
        XCTAssertFalse(model.unauthorized)
    }
    func testNextCardPrefetchSurvivesPromotionWithoutSecondDownload() async throws {
        let provider = try PhotoCacheProvider(paused: true, cardCount: 2)
        let model = SwipeModel(provider: provider)
        await model.load(userID: actor)
        let first = try XCTUnwrap(model.current?.id)
        let next = model.candidates[1]
        guard case .gallery(let photos, _) = next.root.children[0].content else { return XCTFail("Missing gallery") }
        let photo = try XCTUnwrap(photos.first)
        let preview = Task { await model.photo(photo, candidateID: next.id) }
        await waitForCalls(1, provider)
        await model.decide(.pass); await model.finishExit(candidateID: first)
        preview.cancel()
        let visible = Task { await model.photo(photo, candidateID: next.id) }
        for _ in 0..<10 { await Task.yield() }
        await provider.resume(1); await preview.value; await visible.value
        XCTAssertEqual(model.current?.id, next.id)
        XCTAssertNotNil(model.imageData(photoID: photo.id, candidateID: next.id))
        let calls = await provider.calls
        XCTAssertEqual(calls, 1)
    }
    func testByteAndCountLimitsRetainCurrentPhotoAcrossManyDecks() async throws {
        for size in [8, 2_097_152] {
            let provider = try PhotoCacheProvider(size: size)
            let model = SwipeModel(provider: provider)
            for _ in 0..<30 {
                await model.load(userID: actor)
                let (id, photo) = try selected(model)
                await model.photo(photo, candidateID: id)
                XCTAssertNotNil(model.imageData(photoID: photo.id, candidateID: id))
                XCTAssertLessThanOrEqual(model.photos.count, SwipeModel.photoCountLimit)
                XCTAssertLessThanOrEqual(model.photos.values.reduce(0) { $0 + $1.count }, SwipeModel.photoByteLimit)
            }
            model.clear()
            XCTAssertTrue(model.photos.isEmpty)
        }
    }
    func testFailureCanRetryWithoutCachingError() async throws {
        let provider = try PhotoCacheProvider(failFirst: true)
        let model = SwipeModel(provider: provider)
        await model.load(userID: actor)
        let (id, photo) = try selected(model)
        await model.photo(photo, candidateID: id)
        XCTAssertTrue(model.photos.isEmpty)
        await model.photo(photo, candidateID: id)
        XCTAssertNotNil(model.imageData(photoID: photo.id, candidateID: id))
        let calls = await provider.calls
        XCTAssertEqual(calls, 2)
    }
    private func waitForCalls(_ count: Int, _ provider: PhotoCacheProvider) async {
        for _ in 0..<1000 { if await provider.calls >= count { return }; await Task.yield() }
        XCTFail("Photo provider did not receive expected requests")
    }
}

private actor PhotoCacheProvider: SwipeProviding {
    nonisolated let pendingStore: any SwipePendingStoring = EmptyPhotoTestStore()
    private let baseline: Data
    private let paused: Bool, failFirst: Bool
    private let size: Int
    private let stableCandidate: Bool
    private let cardCount: Int
    private var batch = 0
    private var waiting: [Int: CheckedContinuation<Void, Never>] = [:]
    private(set) var calls = 0
    private(set) var cancelled: Set<Int> = []
    init(paused: Bool = false, size: Int = 8, failFirst: Bool = false, stableCandidate: Bool = false, cardCount: Int = 1) throws {
        baseline = try ContractTestSupport.fixture("swipe-deck")
        self.paused = paused; self.size = size; self.failFirst = failFirst
        self.stableCandidate = stableCandidate; self.cardCount = cardCount
    }
    func load(userID: UUID) throws -> SwipeDeck {
        batch += 1
        var object = try JSONSerialization.jsonObject(with: baseline) as! [String: Any]
        var result = object["result"] as! [String: Any]
        result["userId"] = userID.uuidString.lowercased()
        let candidate = (result["candidates"] as! [[String: Any]])[0]
        let oldID = candidate["candidateId"] as! String
        let original = String(data: try JSONSerialization.data(withJSONObject: candidate), encoding: .utf8)!
        result["candidates"] = try (0..<cardCount).map { index in
            let newID = String(format: "20000000-0000-4000-8000-%012d", (stableCandidate ? 1 : batch) * 10 + index)
            return try JSONSerialization.jsonObject(with: Data(original.replacingOccurrences(of: oldID, with: newID).utf8))
        }
        object["result"] = result
        return try SwipeDeck.decode(JSONSerialization.data(withJSONObject: object), userID: userID)
    }
    func submit(_ mutation: SwipeMutation, userID: UUID) throws -> SwipeReceipt { throw ScreenFailure.unavailable }
    func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data {
        calls += 1; let call = calls
        if paused { await withCheckedContinuation { waiting[call] = $0 } }
        if Task.isCancelled { cancelled.insert(call) }
        if failFirst && call == 1 { throw ScreenFailure.unavailable }
        return Data(repeating: UInt8(call % 255), count: size)
    }
    func resume(_ call: Int) { waiting.removeValue(forKey: call)?.resume() }
}
private struct EmptyPhotoTestStore: SwipePendingStoring {
    func read(userID: UUID) throws -> [SwipeMutation] { [] }
    func write(_ mutations: [SwipeMutation], userID: UUID) throws {}
}
