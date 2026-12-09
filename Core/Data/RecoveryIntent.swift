import Auth
import Foundation
import ScoutDomain

/// Only correlation metadata lives here. The SDK exclusively stores PKCE verifiers and tokens.
struct RecoveryIntent: Codable, Equatable {
    enum Phase: Codable, Equatable { case requested, authorized(UUID), updated, cancelled }
    var phase: Phase
    let email: String
    let expiresAt: Date
    var isExpired: Bool { expiresAt <= Date() }
    func matches(email: String?) -> Bool { email?.lowercased() == self.email.lowercased() }
}

struct RecoveryIntentStore: Sendable {
    let storage: any AuthLocalStorage
    let key: String
    func read() throws -> RecoveryIntent? {
        guard let data = try storage.retrieve(key: key) else { return nil }
        return try JSONDecoder().decode(RecoveryIntent.self, from: data)
    }
    func write(_ intent: RecoveryIntent) throws { try storage.store(key: key, value: JSONEncoder().encode(intent)) }
    func remove() throws { try storage.remove(key: key) }
    func cancel() throws {
        guard var intent = try read() else { return }
        // Retain a tombstone: an old reset link must not fall through to ordinary sign-in.
        intent.phase = .cancelled
        try write(intent)
    }
}
