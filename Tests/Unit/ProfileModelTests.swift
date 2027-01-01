import XCTest
@testable import ScoutDomain
@testable import ScoutFeatures

@MainActor
final class ProfileModelTests: XCTestCase {
    let actor = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    func testLatePhotoCannotReplaceNewPrimaryOrClearItAfterSignOut() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"))
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        let old = UUID(), new = UUID()
        model.edit(.photosBio, deferSync: true) { $0.photoIds = [old, new] }
        await provider.pausePhoto(old)
        let first = Task { await model.refreshPrimaryPhoto() }
        await provider.waitUntilPaused()
        model.edit(.photosBio, deferSync: true) { $0.photoIds = [new, old] }
        await model.refreshPrimaryPhoto()
        await provider.resume()
        await first.value
        XCTAssertEqual(model.primaryPhoto, Data(new.uuidString.utf8))
        model.clear()
        XCTAssertNil(model.primaryPhoto)
    }

    func testRadiusRetryKeepsPrivateEditsAndSurvivesRelaunch() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), loseFirstResponse: true)
        let store = ProfileMemoryStore()
        let model = ProfileModel(provider: provider, store: store)
        await model.load(userID: actor)
        model.edit(.photosBio, deferSync: true) { $0.bio = "Unpublished" }
        do { try await model.saveRadius(40); XCTFail("Expected lost response") } catch is URLError {}
        try await model.saveRadius(40)
        XCTAssertEqual(model.draft?.location?.radiusMiles, 40)
        XCTAssertEqual(model.draft?.bio, "Unpublished")
        XCTAssertNotEqual(model.snapshot?.draft.bio, "Unpublished")
        let changes = await provider.radiusChanges
        XCTAssertEqual(changes.count, 2)
        XCTAssertEqual(changes.first, changes.last)
        let other = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await other.load(userID: actor)
        XCTAssertEqual(other.draft?.location?.radiusMiles, 40)
        model.clear()
        other.clear()
    }

    func testCloseChecksActualEditsAndDiscardsOnlyCurrentSection() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"))
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        model.select(.photosBio)
        let original = try XCTUnwrap(model.draft?.bio)
        XCTAssertFalse(model.hasUnsavedChanges)
        model.edit(.photosBio, deferSync: true) { $0.bio = "Typing" }
        XCTAssertTrue(model.hasUnsavedChanges)
        model.edit(.photosBio, deferSync: true) { $0.bio = original }
        XCTAssertFalse(model.hasUnsavedChanges)
        model.edit(.basics, deferSync: true) { $0.firstName = "Retained" }
        model.edit(.photosBio, deferSync: true) { $0.bio = "Discard me" }
        XCTAssertTrue(model.discardSection())
        XCTAssertEqual(model.draft?.bio, original)
        XCTAssertEqual(model.draft?.firstName, "Retained")
        XCTAssertFalse(model.hasUnsavedChanges)
        model.select(.overview)
        XCTAssertTrue(model.hasUnsavedChanges)
        model.clear()
    }

    func testEarlierReceiptDoesNotFlushOrReplaceActiveTyping() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), pause: true)
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        model.edit(.photosBio) { $0.bio = "Earlier" }
        let saving = Task { await model.save() }
        await provider.waitUntilPaused()
        model.edit(.photosBio, deferSync: true) { $0.bio = "Still composing" }
        await provider.resume()
        await saving.value
        let calls = await provider.bodies
        XCTAssertEqual(calls.count, 1)
        XCTAssertEqual(model.draft?.bio, "Still composing")
        model.select(.overview)
        await model.save()
        XCTAssertEqual(model.snapshot?.draft.bio, "Still composing")
        model.clear()
    }

    func testTypingRetainsDraftWithoutNetworkUntilSectionSave() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"))
        let store = ProfileMemoryStore()
        let model = ProfileModel(provider: provider, store: store)
        await model.load(userID: actor)
        model.edit(.photosBio, deferSync: true) { $0.bio = "Still typing" }
        try await Task.sleep(for: .milliseconds(750))
        let requests = await provider.bodies
        XCTAssertTrue(requests.isEmpty)
        XCTAssertEqual(try store.read(userID: actor)?.draft.bio, "Still typing")
        await model.save()
        XCTAssertEqual(model.snapshot?.draft.bio, "Still typing")
        model.clear()
    }

    func testLostResponseRetriesIdenticalBodyBeforeSavingNewEditsAndSurvivesModelRestart() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), loseFirstResponse: true)
        let store = ProfileMemoryStore()
        let model = ProfileModel(provider: provider, store: store)
        await model.load(userID: actor)
        model.edit(.photosBio) { $0.bio = "First unpublished edit" }
        await model.save()
        XCTAssertNotNil(model.local?.pending)
        model.edit(.photosBio) { $0.bio = "Newer unpublished edit" }
        model.clear()
        let restored = ProfileModel(provider: provider, store: store)
        await restored.load(userID: actor)
        XCTAssertEqual(restored.draft?.bio, "Newer unpublished edit")
        await restored.save()
        let calls = await provider.bodies
        XCTAssertEqual(calls.count, 3)
        XCTAssertEqual(calls[0], calls[1])
        XCTAssertNotEqual(calls[1], calls[2])
        XCTAssertNil(restored.local?.pending)
        XCTAssertTrue(restored.local?.dirty.isEmpty == true)
        XCTAssertEqual(restored.snapshot?.draft.bio, "Newer unpublished edit")
        XCTAssertFalse(restored.canSwipe)
        restored.clear()
    }
    func testLeavingLocationEditorIgnoresLateResultsAfterReopening() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"))
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        let original = model.draft?.location
        for fails in [false, true] {
            model.select(.location)
            let old = PausedLocation()
            let lookup = try XCTUnwrap(model.requestLocation(using: old))
            try await old.waitForRequest()
            model.select(.overview)
            model.select(.location)
            let current = PausedLocation()
            let next = try XCTUnwrap(model.requestLocation(using: current))
            try await current.waitForRequest()
            old.finish(fails: fails)
            await lookup.value
            XCTAssertEqual(model.draft?.location, original)
            XCTAssertNil(model.message)
            XCTAssertNil(model.requestLocation(using: current))
            current.finish(fails: false)
            await next.value
            XCTAssertEqual(model.draft?.location?.latitude, 44)
            XCTAssertTrue(model.discardSection())
        }
        model.clear()
    }

    func testPublishShowsProgressUntilResponseAndIgnoresDoubleTap() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), pause: true)
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        XCTAssertEqual(model.phase, .idle)
        let task = Task { await model.publish() }
        await provider.waitUntilPaused()
        XCTAssertEqual(model.phase, .publishing)
        await model.publish()
        XCTAssertEqual(model.phase, .publishing)
        await provider.resume()
        await task.value
        XCTAssertEqual(model.phase, .idle)
        XCTAssertNotNil(model.message)
        let calls = await provider.bodies
        XCTAssertEqual(calls.count, 1)
    }
    func testPublishKeepsPublicationPhaseWhileSavingDirtyDraft() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), pause: true)
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        model.edit(.photosBio, deferSync: true) { $0.bio = "Unsaved text" }
        let task = Task { await model.publish() }
        await provider.waitUntilPaused()
        XCTAssertEqual(model.phase, .publishing)
        await provider.resume()
        await task.value
        XCTAssertEqual(model.phase, .idle)
        let calls = await provider.bodies
        XCTAssertEqual(calls.count, 2)
    }
    func testIncompletePublicationDoesNotTrapLaterPrivateEditsBehindRejectedRequest() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"))
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        await model.publish()
        XCTAssertNotNil(model.message)
        XCTAssertNil(model.local?.pending)
        model.edit(.photosBio) { $0.bio = "New private biography" }
        await model.save()
        XCTAssertNil(model.message)
        XCTAssertEqual(model.snapshot?.draft.bio, "New private biography")
        XCTAssertFalse(model.canSwipe)
        model.clear()
    }
    func testEditsDuringPausedAutosaveDrainAfterDebounceWithoutManualSave() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), pause: true)
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        model.edit(.photosBio) { $0.bio = "First autosaved edit" }
        await provider.waitUntilPaused()
        XCTAssertEqual(model.phase, .savingDraft)
        model.edit(.photosBio) { $0.bio = "Second autosaved edit" }
        try await Task.sleep(for: .milliseconds(700))
        await provider.resume()
        for _ in 0..<2000 { if model.local?.dirty.isEmpty == true && !model.busy { break }; await Task.yield() }
        XCTAssertEqual(model.snapshot?.draft.bio, "Second autosaved edit")
        XCTAssertTrue(model.local?.dirty.isEmpty == true)
        let calls = await provider.bodies
        XCTAssertEqual(calls.count, 2)
        model.clear()
    }
    func testEditDuringPhotoUploadSavesAfterUploadWithoutManualRetry() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), pause: true)
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        let upload = Task { await model.upload(Data([1, 2, 3]), replacing: nil) }
        await provider.waitUntilPaused()
        XCTAssertEqual(model.phase, .uploadingPhoto)
        model.edit(.photosBio) { $0.bio = "Edited while photo uploads" }
        try await Task.sleep(for: .milliseconds(700))
        await provider.resume(); await upload.value
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(model.snapshot?.draft.bio, "Edited while photo uploads")
        XCTAssertTrue(model.local?.dirty.isEmpty == true)
        XCTAssertEqual(model.draft?.photoIds.count, 1)
        model.clear()
    }
    func testAccountClearDuringPendingSaveCannotRestoreOldIdentityOrDraft() async throws {
        let provider = try ProfileTestProvider(data: ContractTestSupport.fixture("profile-builder"), pause: true)
        let model = ProfileModel(provider: provider, store: ProfileMemoryStore())
        await model.load(userID: actor)
        model.edit(.photosBio) { $0.bio = "Private" }
        let task = Task { await model.save() }
        await provider.waitUntilPaused()
        XCTAssertEqual(model.phase, .savingDraft)
        model.clear()
        await provider.resume()
        await task.value
        XCTAssertNil(model.local)
        XCTAssertNil(model.snapshot)
        XCTAssertFalse(model.busy)
        XCTAssertFalse(model.canSwipe)
    }
}
final class ProfileMemoryStore: ProfileDraftStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UUID: ProfileLocalDraft] = [:]
    func read(userID: UUID) throws -> ProfileLocalDraft? { lock.lock(); defer { lock.unlock() }; return values[userID] }
    func write(_ value: ProfileLocalDraft, userID: UUID) throws {
        try value.validate(userID: userID)
        lock.lock(); defer { lock.unlock() }; values[userID] = value
    }
    func remove(userID: UUID) throws { lock.lock(); defer { lock.unlock() }; values[userID] = nil }
}
actor ProfileTestProvider: ProfileProviding {
    private var bytes: Data
    private var receipts: [String: Data] = [:]
    private var loseFirst: Bool
    private var pause: Bool
    private var continuation: CheckedContinuation<Void, Never>?
    private var waiting: CheckedContinuation<Void, Never>?
    private(set) var bodies: [Data] = []
    init(data: Data, loseFirstResponse: Bool = false, pause: Bool = false) throws {
        bytes = data; loseFirst = loseFirstResponse; self.pause = pause
    }
    func load(userID: UUID) async throws -> ProfileSnapshot { try .decode(bytes, userID: userID) }
    private(set) var radiusChanges: [ProfileRadiusChange] = []
    func saveRadius(_ change: ProfileRadiusChange, userID: UUID) async throws -> ProfileSnapshot {
        radiusChanges.append(change)
        if let receipt = receipts[change.idempotencyKey] { return try .decode(receipt, userID: userID) }
        var root = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        var result = root["result"] as! [String: Any]
        var draft = result["draft"] as! [String: Any]
        draft["location"] = ["latitude": 40.78, "longitude": -73.97, "radiusMiles": change.radiusMiles]
        result["draft"] = draft
        result["revision"] = change.expectedRevision + 1
        root["result"] = result
        bytes = try JSONSerialization.data(withJSONObject: root)
        receipts[change.idempotencyKey] = bytes
        if loseFirst { loseFirst = false; throw URLError(.networkConnectionLost) }
        return try .decode(bytes, userID: userID)
    }
    func submit(_ body: Data, userID: UUID, disclosedAvailability: Bool) async throws -> ProfileSnapshot {
        bodies.append(body)
        if pause {
            pause = false
            await withCheckedContinuation { continuation in
                self.continuation = continuation; waiting?.resume(); waiting = nil
            }
        }
        let mutation = try JSONSerialization.jsonObject(with: body) as! [String: Any]
        if mutation["operation"] as? String == "publish" {
            throw try ProfileServiceError.decode(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "test", "error": ["code": "profile_required", "message": "Complete your profile", "retryable": false, "fieldErrors": ["bio": "Add a biography"]]]))
        }
        let key = mutation["idempotencyKey"] as! String
        if let receipt = receipts[key] { return try .decode(receipt, userID: userID) }
        var root = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        var result = root["result"] as! [String: Any]
        var draft = result["draft"] as! [String: Any]
        if mutation["operation"] as? String == "savePhotosBio" {
            draft["bio"] = mutation["bio"]; draft["photoIds"] = mutation["photoIds"]
        }
        result["draft"] = draft
        result["revision"] = (result["revision"] as! Int) + 1
        root["result"] = result
        bytes = try JSONSerialization.data(withJSONObject: root)
        receipts[key] = bytes
        if loseFirst { loseFirst = false; throw URLError(.networkConnectionLost) }
        return try .decode(bytes, userID: userID)
    }
    func upload(_ jpeg: Data, replacing: UUID?, revision: Int, idempotencyKey: UUID, userID: UUID) async throws -> ProfileSnapshot {
        if pause {
            pause = false
            await withCheckedContinuation { continuation in
                self.continuation = continuation; waiting?.resume(); waiting = nil
            }
        }
        var root = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
        var result = root["result"] as! [String: Any]
        var draft = result["draft"] as! [String: Any]
        draft["photoIds"] = ["20000000-0000-4000-8000-000000000001"]
        result["draft"] = draft; result["revision"] = revision + 1; root["result"] = result
        bytes = try JSONSerialization.data(withJSONObject: root)
        return try .decode(bytes, userID: userID)
    }
    private var pausedPhoto: UUID?
    func pausePhoto(_ id: UUID) { pausedPhoto = id }
    func photo(_ photoID: UUID, userID: UUID) async throws -> Data {
        if pausedPhoto == photoID {
            await withCheckedContinuation { continuation in
                self.continuation = continuation; waiting?.resume(); waiting = nil
            }
        }
        return Data(photoID.uuidString.utf8)
    }
    func waitUntilPaused() async {
        if continuation != nil { return }
        await withCheckedContinuation { waiting = $0 }
    }
    func resume() { continuation?.resume(); continuation = nil }
}

@MainActor
private final class PausedLocation: OnboardingLocationProviding {
    private var pending: CheckedContinuation<OnboardingArea, Error>?
    func requestArea() async throws -> OnboardingArea {
        try await withCheckedThrowingContinuation { pending = $0 }
    }
    func waitForRequest() async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while pending == nil {
            guard ContinuousClock.now < deadline else { throw OnboardingDeviceFailure.unavailable }
            await Task.yield()
        }
    }
    func finish(fails: Bool) {
        if fails { pending?.resume(throwing: OnboardingDeviceFailure.denied) }
        else { pending?.resume(returning: .init(latitude: 44, longitude: -70)) }
        pending = nil
    }
}
