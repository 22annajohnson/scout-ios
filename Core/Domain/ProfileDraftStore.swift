import Foundation

public struct ProfilePendingSave: Codable, Equatable, Sendable {
    public enum Payload: Codable, Equatable, Sendable {
        case section(body: Data, section: ProfileSection?, savedDraft: ProfileDraft)
        case resume(body: Data, section: ProfileSection)
        case photo(jpeg: Data, replacing: UUID?, revision: Int, key: UUID)
    }
    public let payload: Payload
    // Older queued publications have no notice. Never infer it from a refreshed overview.
    public let disclosedAvailability: Bool?
    public init(payload: Payload, disclosedAvailability: Bool? = nil) {
        self.payload = payload
        self.disclosedAvailability = disclosedAvailability
    }
    public func expectedRevision() throws -> Int {
        switch payload {
        case let .photo(_, _, revision, _): return revision
        case let .section(body, _, _), let .resume(body, _):
            let object = try SwipeJSON.object(JSONSerialization.jsonObject(with: body))
            return try SwipeJSON.integer(object["expectedRevision"], range: 0...9_007_199_254_740_991)
        }
    }
}
public struct ProfileLocalDraft: Codable, Equatable, Sendable {
    public let version: Int
    public let userID: UUID
    public var revision: Int
    public var draft: ProfileDraft
    public var dirty: Set<ProfileSection>
    public var section: ProfileSection
    public var resumeDirty: Bool
    public var pending: ProfilePendingSave?
    public init(userID: UUID, revision: Int, draft: ProfileDraft, dirty: Set<ProfileSection> = [], section: ProfileSection, pending: ProfilePendingSave? = nil) {
        version = 1; self.userID = userID; self.revision = revision; self.draft = draft
        self.dirty = dirty; self.section = section; self.pending = pending; self.resumeDirty = false
    }
    public func validate(userID: UUID) throws {
        guard version == 1, self.userID == userID, (0...9_007_199_254_740_991).contains(revision),
              !dirty.contains(.overview), draft.bio.unicodeScalars.count <= 200,
              draft.photoIds.count <= 3, Set(draft.photoIds).count == draft.photoIds.count else { throw ProfileDraftStorageFailure.invalid }
        if let pending {
            switch pending.payload {
            case let .section(body, _, _), let .resume(body, _):
                guard !body.isEmpty, body.count <= 65_536 else { throw ProfileDraftStorageFailure.invalid }
            case let .photo(jpeg, _, revision, _):
                guard !jpeg.isEmpty, jpeg.count <= 2_097_152, revision >= 0 else { throw ProfileDraftStorageFailure.invalid }
            }
        }
    }
}
public enum ProfileDraftStorageFailure: Error { case invalid, unavailable }
public protocol ProfileDraftStoring: Sendable {
    func read(userID: UUID) throws -> ProfileLocalDraft?
    func write(_ value: ProfileLocalDraft, userID: UUID) throws
    func remove(userID: UUID) throws
}
