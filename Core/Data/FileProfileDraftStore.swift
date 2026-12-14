import CryptoKit
import Foundation
import ScoutDomain

/// Private unsent edits and one frozen retry, isolated by account and backend environment.
/// Atomic, device-protected files are excluded from backups; no credentials are stored.
public struct FileProfileDraftStore: ProfileDraftStoring {
    private let directory: URL
    public init(baseURL: URL, root: URL? = nil) throws {
        let environment = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let digest = SHA256.hash(data: Data(environment.utf8)).map { String(format: "%02x", $0) }.joined()
        let base = try root ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        directory = base.appending(path: "ScoutPrivateProfiles").appending(path: digest, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var url = directory; var values = URLResourceValues(); values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
    private func file(_ userID: UUID) -> URL { directory.appending(path: userID.uuidString.lowercased() + ".json") }
    public func read(userID: UUID) throws -> ProfileLocalDraft? {
        let url = file(userID)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= 3_000_000 else { throw ProfileDraftStorageFailure.invalid }
        let value = try Self.decodeDraft(Data(contentsOf: url))
        try value.validate(userID: userID)
        return value
    }
    // Only the on-device cache predates the miles-only wire contract.
    static func decodeDraft(_ data: Data) throws -> ProfileLocalDraft {
        let decoder = JSONDecoder()
        do { return try decoder.decode(ProfileLocalDraft.self, from: data) }
        catch DecodingError.keyNotFound(let key, _) where key.stringValue == "radiusMiles" {
            guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ProfileDraftStorageFailure.invalid
            }
            func migrate(_ value: Any?) throws -> [String: Any] {
                guard var draft = value as? [String: Any] else { throw ProfileDraftStorageFailure.invalid }
                if var location = draft["location"] as? [String: Any],
                   let old = location.removeValue(forKey: "radiusKm") as? Int {
                    guard (1...100).contains(old), location["radiusMiles"] == nil else { throw ProfileDraftStorageFailure.invalid }
                    let miles = Measurement(value: Double(old), unit: UnitLength.kilometers).converted(to: .miles)
                    location["radiusMiles"] = max(1, Int(miles.value.rounded()))
                    draft["location"] = location
                }
                return draft
            }
            root["draft"] = try migrate(root["draft"])
            if var pending = root["pending"] as? [String: Any],
               var payload = pending["payload"] as? [String: Any],
               var section = payload["section"] as? [String: Any] {
                section["savedDraft"] = try migrate(section["savedDraft"])
                payload["section"] = section
                pending["payload"] = payload
                root["pending"] = pending
            }
            var record = try decoder.decode(ProfileLocalDraft.self, from: JSONSerialization.data(withJSONObject: root))
            if case .section(_, .location, _)? = record.pending?.payload {
                // Rebuild in miles with a fresh key, never change a frozen request under its old key.
                record.pending = nil
                record.dirty.insert(.location)
            }
            return record
        }
    }

    public func write(_ value: ProfileLocalDraft, userID: UUID) throws {
        try value.validate(userID: userID)
        let bytes = try JSONEncoder().encode(value)
        guard bytes.count <= 3_000_000 else { throw ProfileDraftStorageFailure.invalid }
        try bytes.write(to: file(userID), options: [.atomic, .completeFileProtection])
    }
    public func remove(userID: UUID) throws {
        let url = file(userID)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
