import Foundation
@testable import ScoutDomain
import ScoutFeatures
import XCTest

@MainActor final class OnboardingModelTests: XCTestCase {
    private func snapshot(_ name: String = "onboarding-basics") throws -> OnboardingSnapshot {
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "json"))
        return try .decode(Data(contentsOf: url), expectedUserID: UUID(uuidString: "11111111-1111-4111-8111-111111111111")!)
    }
    func testServerFeedbackIsUsedAndClearedWithAccountState() async throws {
        let initial = try snapshot()
        var screen = initial.screen
        screen.onboardingMessages = [.basicsInvalid: "Server basics validation", .locationDenied: "Server location advice", .saving: "Server saving status"]
        let state = OnboardingSnapshot(userID: initial.userID, revision: initial.revision, currentStep: initial.currentStep,
            reachedStep: initial.reachedStep, completed: initial.completed, firstName: initial.firstName, age: initial.age,
            sportID: initial.sportID, locationStatus: initial.locationStatus, latitude: initial.latitude, longitude: initial.longitude,
            photoStatus: initial.photoStatus, photoID: initial.photoID, screen: screen)
        let model = OnboardingModel(provider: OnboardingModelStub(state: state))
        await model.load(userID: state.userID)
        await model.saveBasics()
        XCTAssertEqual(model.message, "Server basics validation")
        model.deviceFailure(OnboardingDeviceFailure.denied)
        XCTAssertEqual(model.message, "Server location advice")
        XCTAssertEqual(model.text(.saving), "Server saving status")
        model.clear()
        XCTAssertEqual(model.text(.saving), OnboardingMessageKey.saving.offlineFallback)
        XCTAssertNil(model.message)
    }

    func testPhotoPreviewIsImmediateButFailedReplacementCannotCompleteWithOldPhoto() async throws {
        let state = try snapshot("onboarding-saved-photo")
        let provider = PendingPhotoProvider(state: state)
        let model = OnboardingModel(provider: provider)
        await model.load(userID: state.userID)
        let jpeg = Data([4, 5, 6])
        model.stagePhoto(Data([9]))
        model.stagePhoto(jpeg)
        XCTAssertEqual(model.form.photoData, jpeg)
        XCTAssertFalse(model.canRetryPhoto)
        XCTAssertFalse(model.isBusy)
        let before = await provider.uploads
        XCTAssertTrue(before.isEmpty)
        let task = Task { await model.confirmPhoto() }
        await provider.waitForUpload()
        XCTAssertEqual(model.form.photoData, jpeg)
        XCTAssertEqual(model.snapshot?.photoID, state.photoID)
        XCTAssertTrue(model.hasPendingPhoto)
        await provider.finishUpload()
        await task.value
        XCTAssertTrue(model.canRetryPhoto)
        await model.submit(.savePhoto, values: .photo(try XCTUnwrap(state.photoID)))
        let calls = await provider.submissions
        XCTAssertEqual(calls, 0, "A failed replacement must not finish using the previous saved photo")
        model.clear()
        XCTAssertNil(model.form.photoData)
        XCTAssertFalse(model.hasPendingPhoto)
    }
    func testMatchingPhotoReceiptKeepsPreviewWithoutDownloadingItAgain() async throws {
        let state = try snapshot("onboarding-saved-photo")
        let provider = PendingPhotoProvider(state: state, succeeds: true)
        let model = OnboardingModel(provider: provider)
        await model.load(userID: state.userID)
        let jpeg = Data([4, 5, 6])
        model.stagePhoto(Data([9]))
        model.stagePhoto(jpeg)
        XCTAssertEqual(model.form.photoData, jpeg)
        XCTAssertFalse(model.canRetryPhoto)
        XCTAssertFalse(model.isBusy)
        let before = await provider.uploads
        XCTAssertTrue(before.isEmpty)
        let task = Task { await model.confirmPhoto() }
        await provider.waitForUpload(); await provider.finishUpload(); await task.value
        XCTAssertEqual(model.form.photoData, jpeg)
        XCTAssertFalse(model.hasPendingPhoto)
        let reads = await provider.photoReads
        XCTAssertEqual(reads, 1, "Only the original saved image is downloaded; the matching upload uses local preview bytes")
        let uploads = await provider.uploads
        let submitted = await provider.submitted
        XCTAssertEqual(uploads, [jpeg])
        XCTAssertEqual(submitted?.expectedRevision, state.revision + 1)
        XCTAssertEqual(submitted?.values, .photo(try XCTUnwrap(model.snapshot?.photoID)))
    }
    func testNewerServerDraftAbandonsStalePhotoWithoutFinalizingIt() async throws {
        let state = try snapshot("onboarding-saved-photo")
        let provider = PendingPhotoProvider(state: state, succeeds: true, advanced: true)
        let model = OnboardingModel(provider: provider)
        await model.load(userID: state.userID)
        model.stagePhoto(Data([9]))
        let task = Task { await model.confirmPhoto() }
        await provider.waitForUpload()
        await provider.finishUpload()
        await task.value
        XCTAssertEqual(model.snapshot?.revision, state.revision + 2)
        XCTAssertFalse(model.hasPendingPhoto)
        XCTAssertEqual(model.form.photoData, Data([1, 2, 3]))
        let calls = await provider.submissions
        XCTAssertEqual(calls, 0)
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

private actor PendingPhotoProvider: OnboardingProviding {
    var state: OnboardingSnapshot
    let succeeds: Bool
    var submissions = 0
    var uploads: [Data] = []
    var submitted: OnboardingMutation?
    var photoReads = 0
    private var uploadContinuation: CheckedContinuation<Void, Never>?
    private var startedContinuation: CheckedContinuation<Void, Never>?
    private var started = false
    let advanced: Bool
    init(state: OnboardingSnapshot, succeeds: Bool = false, advanced: Bool = false) {
        self.state = state; self.succeeds = succeeds; self.advanced = advanced
    }
    func waitForUpload() async {
        if started { return }
        await withCheckedContinuation { startedContinuation = $0 }
    }
    func finishUpload() { uploadContinuation?.resume(); uploadContinuation = nil }
    func load(userID: UUID) async throws -> OnboardingSnapshot { state }
    func submit(_ mutation: OnboardingMutation, userID: UUID) async throws -> OnboardingSnapshot { submissions += 1; submitted = mutation; return state }
    func photo(_ photoID: UUID, userID: UUID) async throws -> Data { photoReads += 1; return Data([1, 2, 3]) }
    func upload(_ jpeg: Data, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> OnboardingPhotoReceipt {
        uploads.append(jpeg)
        started = true
        await withCheckedContinuation { continuation in
            uploadContinuation = continuation; startedContinuation?.resume(); startedContinuation = nil
        }
        guard succeeds else { throw ScreenFailure.unavailable }
        state = OnboardingSnapshot(userID: state.userID, revision: revision + (advanced ? 2 : 1), currentStep: state.currentStep,
            reachedStep: state.reachedStep, completed: false, firstName: state.firstName, age: state.age,
            sportID: state.sportID, locationStatus: state.locationStatus, latitude: state.latitude,
            longitude: state.longitude, photoStatus: .saved, photoID: advanced ? UUID() : idempotencyKey, screen: state.screen)
        return OnboardingPhotoReceipt(userID: userID, photoID: idempotencyKey, revision: revision + 1)
    }
}
