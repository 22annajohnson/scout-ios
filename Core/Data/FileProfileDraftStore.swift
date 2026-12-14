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
        let data = try Data(contentsOf: url)
        do {
            let value = try JSONDecoder().decode(ProfileLocalDraft.self, from: data)
            try value.validate(userID: userID)
            return value
        } catch DecodingError.keyNotFound(let key, _) where key.stringValue == "radiusMiles"
            && data.range(of: Data(#""radiusKm""#.utf8)) != nil {
            // Discard obsolete development drafts. The next load uses the server profile.
            try remove(userID: userID)
            return nil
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
