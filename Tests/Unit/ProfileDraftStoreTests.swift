import XCTest
@testable import ScoutData
@testable import ScoutDomain

final class ProfileDraftStoreTests: XCTestCase {
    func testPreviousDeviceDraftKeepsEditsAndRebuildsPendingLocationInMiles() throws {
        let draft = ProfileDraft(bio: "Still private", location: .init(latitude: 40, longitude: -74, radiusMiles: 40))
        let pending = ProfilePendingSave(payload: .section(body: Data([1]), section: .location, savedDraft: draft))
        let record = ProfileLocalDraft(userID: UUID(), revision: 7, draft: draft, dirty: [.photosBio], section: .location, pending: pending)
        let old = String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
            .replacingOccurrences(of: #""radiusMiles":40"#, with: #""radiusKm":64"#)
        let migrated = try FileProfileDraftStore.decodeDraft(Data(old.utf8))
        XCTAssertEqual(migrated.draft, draft)
        XCTAssertEqual(migrated.dirty, [.photosBio, .location])
        XCTAssertNil(migrated.pending)
        XCTAssertEqual(migrated.revision, 7)
    }

    func testRestartPreservesFrozenRetryAndPrivateDraftButNeverCrossesAccountOrEnvironment() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let base = URL(string: "https://scout.invalid")!
        let actor = UUID(), other = UUID()
        let store = try FileProfileDraftStore(baseURL: base, root: root)
        let draft = ProfileDraft(firstName: "Local tester", age: 28, bio: "Unpublished edit")
        let body = try ProfileMutation(expectedRevision: 5, change: .photosBio(photoIds: [], bio: draft.bio)).encoded()
        let record = ProfileLocalDraft(userID: actor, revision: 5, draft: draft, dirty: [.photosBio], section: .photosBio, pending: .init(payload: .section(body: body, section: .photosBio, savedDraft: draft)))
        try store.write(record, userID: actor)
        let fresh = try FileProfileDraftStore(baseURL: base, root: root)
        XCTAssertEqual(try fresh.read(userID: actor), record)
        XCTAssertNil(try fresh.read(userID: other))
        XCTAssertNil(try FileProfileDraftStore(baseURL: URL(string: "https://different.invalid")!, root: root).read(userID: actor))
        XCTAssertThrowsError(try store.write(record, userID: other))
        try fresh.remove(userID: actor)
        XCTAssertNil(try store.read(userID: actor))
    }
    func testOversizePendingPhotoCannotBePersisted() throws {
        let actor = UUID()
        let record = ProfileLocalDraft(userID: actor, revision: 0, draft: .init(), section: .photosBio,
            pending: .init(payload: .photo(jpeg: Data(repeating: 0, count: 2_097_153), replacing: nil, revision: 0, key: UUID())))
        XCTAssertThrowsError(try record.validate(userID: actor))
    }
}
