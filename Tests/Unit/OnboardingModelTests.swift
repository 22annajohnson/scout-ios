import Foundation
import ScoutDomain
import ScoutFeatures
import XCTest

@MainActor final class OnboardingModelTests: XCTestCase {
    private func snapshot(_ name: String = "onboarding-basics") throws -> OnboardingSnapshot {
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json"))
        return try .decode(Data(contentsOf: url), expectedUserID: UUID(uuidString: "11111111-1111-4111-8111-111111111111")!)
    }
    func testUncertainSubmissionRetryReusesKeyButChangedValuesUseNewKey() async throws {
        let state = try snapshot()
        let provider = OnboardingModelStub(state: state)
        let model = OnboardingModel(provider: provider)
        await model.load(userID: state.userID)
        await model.submit(.saveBasics, values: .basics(firstName: "Alex", age: 25))
        await model.submit(.saveBasics, values: .basics(firstName: "Alex", age: 25))
        await model.submit(.saveBasics, values: .basics(firstName: "Alex", age: 26))
        let mutations = await provider.mutations
        XCTAssertEqual(mutations.count, 3)
        XCTAssertEqual(mutations[0].idempotencyKey, mutations[1].idempotencyKey)
        XCTAssertNotEqual(mutations[1].idempotencyKey, mutations[2].idempotencyKey)
        XCTAssertEqual(model.snapshot?.revision, state.revision)
    }
    func testClearDuringLoadDiscardsLateAccountStateAndPhoto() async throws {
        let state = try snapshot("onboarding-saved-photo")
        let provider = OnboardingModelStub(state: state, pauseLoad: true)
        let model = OnboardingModel(provider: provider)
        let task = Task { await model.load(userID: state.userID) }
        await provider.waitUntilLoading()
        model.form.firstName = "Unsaved"
        model.clear()
        await provider.resumeLoad()
        await task.value
        XCTAssertNil(model.snapshot)
        XCTAssertEqual(model.form.firstName, "")
        XCTAssertNil(model.form.photoData)
        let reads = await provider.photoReads
        XCTAssertEqual(reads, 0)
    }
    func testResumedPhotoIsLoadedFromAuthenticatedProviderAndDoesNotCompleteSetup() async throws {
        let state = try snapshot("onboarding-saved-photo")
        let provider = OnboardingModelStub(state: state)
        let model = OnboardingModel(provider: provider)
        await model.load(userID: state.userID)
        XCTAssertEqual(model.form.photoData, Data([1, 2, 3]))
        XCTAssertEqual(model.snapshot?.completed, false)
        let reads = await provider.photoReads
        XCTAssertEqual(reads, 1)
    }
    func testRevisionConflictReloadsStateAndDoesNotReplayStaleMutation() async throws {
        let state = try snapshot()
        let provider = OnboardingModelStub(state: state, conflict: true)
        let model = OnboardingModel(provider: provider)
        await model.load(userID: state.userID)
        await model.submit(.back)
        let loads = await provider.loads
        let mutations = await provider.mutations
        XCTAssertEqual(loads, 2)
        XCTAssertEqual(mutations.count, 1)
        XCTAssertEqual(model.message, "Reload your setup.")
    }
}

private actor OnboardingModelStub: OnboardingProviding {
    let state: OnboardingSnapshot
    let pauseLoad: Bool
    let conflict: Bool
    var mutations: [OnboardingMutation] = []
    var photoReads = 0
    var loads = 0
    private var loadContinuation: CheckedContinuation<Void, Never>?
    private var startedContinuation: CheckedContinuation<Void, Never>?
    init(state: OnboardingSnapshot, pauseLoad: Bool = false, conflict: Bool = false) {
        self.state = state; self.pauseLoad = pauseLoad; self.conflict = conflict
    }
    func waitUntilLoading() async {
        if loads > 0 { return }
        await withCheckedContinuation { startedContinuation = $0 }
    }
    func resumeLoad() { loadContinuation?.resume(); loadContinuation = nil }
    func load(userID: UUID) async throws -> OnboardingSnapshot {
        loads += 1
        if pauseLoad {
            await withCheckedContinuation { continuation in
                loadContinuation = continuation
                startedContinuation?.resume(); startedContinuation = nil
            }
        }
        return state
    }
    func submit(_ mutation: OnboardingMutation, userID: UUID) async throws -> OnboardingSnapshot {
        mutations.append(mutation)
        if conflict {
            let body = Data(#"{"version":1,"requestId":"conflict","error":{"code":"revision_conflict","message":"Reload your setup.","retryable":false,"fieldErrors":{}}}"#.utf8)
            throw try OnboardingServiceError.decode(body)
        }
        throw ScreenFailure.unavailable
    }
    func upload(_ jpeg: Data, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> OnboardingPhotoReceipt { throw ScreenFailure.unavailable }
    func photo(_ photoID: UUID, userID: UUID) async throws -> Data { photoReads += 1; return Data([1, 2, 3]) }
}
