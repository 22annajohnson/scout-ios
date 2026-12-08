import Foundation
import ScoutData
import Security
import XCTest

/// Opt-in simulator checkpoint. The ephemeral file is supplied locally, never by CI or the repository.
final class LiveSessionIntegrationTests: XCTestCase {
    func testNativeSupabaseToSpringBootSession() async throws {
        let url = URL(fileURLWithPath: "/private/tmp/scout-dev-integration-credentials.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("Live development credentials were not supplied locally.")
        }
        struct Credentials: Decodable { let email: String; let password: String }
        let probe: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "com.scout.v2.keychain-probe",
                                   kSecAttrAccount as String: "test",
                                   kSecValueData as String: Data("nonsecret-probe".utf8)]
        SecItemDelete(probe as CFDictionary)
        let status = SecItemAdd(probe as CFDictionary, nil)
        SecItemDelete(probe as CFDictionary)
        guard status == errSecSuccess else {
            XCTFail("Simulator Keychain unavailable (OSStatus \(status)); live session persistence cannot be verified.")
            return
        }
        let credentials = try JSONDecoder().decode(Credentials.self, from: Data(contentsOf: url))
        let service = try SupabaseSessionAuthenticator(
            projectURL: URL(string: "https://lrcpifrphqymisfdltue.supabase.co")!,
            publishableKey: "sb_publishable_JvxJ6b5ZUWTqmr5Bo3Zaqw_uJNC7jd7",
            backendURL: URL(string: ProcessInfo.processInfo.environment["SCOUT_BFF_URL"] ?? "https://scout-backend-7trc.onrender.com")!)
        // The adapter compares Spring Boot's verified subject with the actual SDK session user.
        let identity = try await service.signIn(email: credentials.email, password: credentials.password)
        let restored = try await service.restore()
        XCTAssertTrue(restored == identity, "Restored identity must match the server-verified signed-in identity.")
        try await service.signOut()
        let signedOut = try await service.restore()
        XCTAssertNil(signedOut)
    }
}
