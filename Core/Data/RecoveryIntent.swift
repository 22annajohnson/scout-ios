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

import Security

/// Unlike the SDK wrapper, distinguishes an absent item from a genuine Keychain failure.
struct RecoveryKeychainStorage: AuthLocalStorage {
    let service = "com.scout.v2.recovery.development"
    private func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }
    func retrieve(key: String) throws -> Data? {
        var attributes = query(key)
        attributes[kSecReturnData as String] = true
        attributes[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data else { throw AuthenticationFailure.unavailable }
        return data
    }
    func store(key: String, value: Data) throws {
        var attributes = query(key)
        attributes[kSecValueData as String] = value
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            try check(SecItemUpdate(query(key) as CFDictionary, [kSecValueData as String: value] as CFDictionary))
        } else { try check(status) }
    }
    func remove(key: String) throws {
        let status = SecItemDelete(query(key) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }
    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
