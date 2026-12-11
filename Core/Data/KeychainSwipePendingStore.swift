import CryptoKit
import Foundation
import ScoutDomain
import Security

/// No tokens, pictures or profile copy. A different service URL cannot replay these decisions.
public struct KeychainSwipePendingStore: SwipePendingStoring {
    private let service: String
    public init(baseURL: URL) {
        let environment = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let digest = SHA256.hash(data: Data(environment.utf8)).map { String(format: "%02x", $0) }.joined()
        service = "com.scout.v2.swipe.pending." + digest
    }
    private func query(_ userID: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: userID.uuidString.lowercased()]
    }
    public func read(userID: UUID) throws -> [SwipeMutation] {
        var attributes = query(userID)
        attributes[kSecReturnData as String] = true; attributes[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        try check(status)
        guard let data = result as? Data else { throw SwipePendingStorageFailure.invalid }
        return try SwipePendingSnapshot.decode(data, userID: userID).mutations
    }
    public func write(_ mutations: [SwipeMutation], userID: UUID) throws {
        let data = try JSONEncoder().encode(SwipePendingSnapshot(userID: userID, mutations: mutations))
        guard data.count <= 32_768 else { throw SwipePendingStorageFailure.full }
        // Update first: writes are atomic, including an empty acknowledged queue.
        let status = SecItemUpdate(query(userID) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var attributes = query(userID)
            attributes[kSecValueData as String] = data
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let added = SecItemAdd(attributes as CFDictionary, nil)
            if added == errSecDuplicateItem {
                try check(SecItemUpdate(query(userID) as CFDictionary, [kSecValueData as String: data] as CFDictionary))
            } else { try check(added) }
        } else { try check(status) }
    }
    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
