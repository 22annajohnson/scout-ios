import Auth
import CryptoKit
import Foundation
@testable import ScoutData
import ScoutDomain
import ScoutFeatures
import XCTest

final class RecoveryAdapterTests: XCTestCase {
    private let callback = URL(string: "scout://auth/callback?code=offline-code")!
    @MainActor func testSignupDistinguishesProviderRejectionFromSessionFailure() async {
        let cases: [(String?, AuthMessageKey)] = [
            ("email_exists", .emailAlreadyRegistered), ("user_already_exists", .emailAlreadyRegistered),
            ("unexpected_failure", .signupUnavailable), ("over_email_send_rate_limit", .rateLimited),
            (nil, .signupVerificationFailed)
        ]
        for (code, expected) in cases {
            let transport = RecoveryTransport()
            await transport.setSignupError(code)
            let storage = MemoryRecoveryStorage()
            let store = RecoveryIntentStore(storage: storage, key: "intent")
            let model = AuthenticationModel(service: make(transport, storage, store, verifiedID: UUID()))
            let form = NativeFormState()
            form.email = "player@example.com"
            form.password = "offline-test-password"
            form.passwordConfirmation = form.password
            await model.signUp(form: form, legalConfigured: true)
            XCTAssertEqual(model.message, expected)
            XCTAssertNil(model.verifiedUserID)
            XCTAssertFalse(model.confirmationPending)
            XCTAssertTrue(form.password.isEmpty && form.passwordConfirmation.isEmpty)
        }
    }

    func testRealAdapterRejectsWrongEmailAndBFFIdentity() async throws {
        for wrongEmail in [true, false] {
            let transport = RecoveryTransport()
            let storage = MemoryRecoveryStorage()
            let store = RecoveryIntentStore(storage: storage, key: "intent")
            let id = transport.id
            let adapter = make(transport, storage, store, verifiedID: wrongEmail ? id : UUID())
            try await adapter.requestPasswordReset(email: wrongEmail ? "other@example.com" : "player@example.com")
            do { _ = try await adapter.callbackFlow(callback); XCTFail("Mismatched recovery must fail") }
            catch { XCTAssertEqual(error as? AuthenticationFailure, .expired) }
            XCTAssertEqual(try store.read()?.phase, .cancelled)
            let flow = try await adapter.restoreFlow()
            XCTAssertEqual(flow, .signedOut)
        }
    }
    func testExpiredAndCancelledIntentNeverExchangeCode() async throws {
        for phase in [RecoveryIntent.Phase.requested, .cancelled] {
            let transport = RecoveryTransport(); let storage = MemoryRecoveryStorage()
            let store = RecoveryIntentStore(storage: storage, key: "intent")
            try store.write(RecoveryIntent(phase: phase, email: "player@example.com", expiresAt: phase == .requested ? .distantPast : .distantFuture))
            let adapter = make(transport, storage, store, verifiedID: transport.id)
            do { _ = try await adapter.callbackFlow(callback); XCTFail("Invalid intent must fail") }
            catch { XCTAssertEqual(error as? AuthenticationFailure, .expired) }
            let calls = await transport.tokenRequests
            XCTAssertEqual(calls, 0)
        }
    }
    func testRecoveryRestoresAcrossFreshClientAndUpdateCleansSessionDespiteLogoutOutage() async throws {
        let transport = RecoveryTransport(); let storage = MemoryRecoveryStorage()
        let store = RecoveryIntentStore(storage: storage, key: "intent")
        let first = make(transport, storage, store, verifiedID: transport.id)
        try await first.requestPasswordReset(email: "player@example.com")
        let authorized = try await first.callbackFlow(callback)
        XCTAssertEqual(authorized, .passwordRecovery)
        let fresh = make(transport, storage, store, verifiedID: transport.id)
        let restored = try await fresh.restoreFlow()
        XCTAssertEqual(restored, .passwordRecovery)
        await transport.setUpdateFailure(true)
        do { try await fresh.updatePassword("offline-test-password"); XCTFail("Update error must not complete") } catch {}
        guard case .authorized = try store.read()?.phase else { return XCTFail("Failed update retains retry authority") }
        await transport.setUpdateFailure(false)
        await transport.setLogoutFailure(true)
        try await fresh.updatePassword("offline-test-password")
        XCTAssertEqual(try store.read()?.phase, .updated)
        let completed = try await fresh.restoreFlow()
        XCTAssertEqual(completed, .passwordUpdated)
        try store.remove()
        let afterCleanup = make(transport, storage, store, verifiedID: transport.id)
        let signedOut = try await afterCleanup.restoreFlow()
        XCTAssertEqual(signedOut, .signedOut)
    }
    func testOrdinarySDKSessionCannotUpdatePassword() async throws {
        let transport = RecoveryTransport(); let storage = MemoryRecoveryStorage()
        let store = RecoveryIntentStore(storage: storage, key: "intent")
        let adapter = make(transport, storage, store, verifiedID: transport.id)
        _ = try await adapter.signIn(email: "player@example.com", password: "offline-test-password")
        let recreated = make(transport, storage, store, verifiedID: transport.id)
        let ordinary = try await recreated.restoreFlow()
        XCTAssertEqual(ordinary, .verified(transport.id))
        do { try await recreated.updatePassword("offline-new-password"); XCTFail("Ordinary session must not grant recovery") }
        catch { XCTAssertEqual(error as? AuthenticationFailure, .expired) }
        let calls = await transport.updateRequests
        XCTAssertEqual(calls, 0)
    }
    @MainActor func testSamePasswordProviderErrorShowsPolicyMessageAndAllowsRetry() async throws {
        let transport = RecoveryTransport(); let storage = MemoryRecoveryStorage()
        let store = RecoveryIntentStore(storage: storage, key: "intent")
        let adapter = make(transport, storage, store, verifiedID: transport.id)
        try await adapter.requestPasswordReset(email: "player@example.com")
        _ = try await adapter.callbackFlow(callback)
        let model = AuthenticationModel(service: adapter)
        await model.restore()
        await transport.setSamePassword(true)
        let form = NativeFormState()
        form.password = "offline-old-password"; form.passwordConfirmation = form.password
        await model.updatePassword(form: form)
        XCTAssertEqual(model.message, .weakPassword)
        let document = try ScreenDocument.decode(ContractTestSupport.fixture("recovery-new-password"), capability: .recovery)
        XCTAssertEqual(document.authMessages[.weakPassword], "Choose a strong password that is different from your current password.")
        XCTAssertEqual(model.recoveryState, .passwordRecovery)
        XCTAssertNil(model.verifiedUserID)
        XCTAssertEqual(form.password, "")
        XCTAssertEqual(form.passwordConfirmation, "")
        await transport.setSamePassword(false)
        form.password = "offline-different-password"; form.passwordConfirmation = form.password
        await model.updatePassword(form: form)
        XCTAssertEqual(model.recoveryState, .passwordUpdated)
        XCTAssertNil(model.message)
    }
    func testOnboardingNeverUsesRecoverySessionOrAnotherAccountToken() async throws {
        let transport = RecoveryTransport(); let storage = MemoryRecoveryStorage()
        let store = RecoveryIntentStore(storage: storage, key: "intent")
        let adapter = make(transport, storage, store, verifiedID: transport.id)
        try await adapter.requestPasswordReset(email: "player@example.com")
        _ = try await adapter.callbackFlow(callback)
        let provider = try adapter.onboardingProvider(baseURL: URL(string: "https://offline.invalid")!)
        do { _ = try await provider.load(userID: transport.id); XCTFail("Recovery session must not reach onboarding transport") }
        catch { XCTAssertEqual(error as? ScreenFailure, .unauthorized) }
        _ = try await adapter.signIn(email: "player@example.com", password: "offline-test-password")
        do { _ = try await provider.load(userID: UUID()); XCTFail("Different account must not reach onboarding transport") }
        catch { XCTAssertEqual(error as? ScreenFailure, .unauthorized) }
    }
    func testNormalSignInAfterRecoveryAllowsOnboardingButRejectsOldCallback() async throws {
        for completes in [false, true] {
            let transport = RecoveryTransport(); let storage = MemoryRecoveryStorage()
            let store = RecoveryIntentStore(storage: storage, key: "intent")
            let adapter = make(transport, storage, store, verifiedID: transport.id)
            try await adapter.requestPasswordReset(email: "player@example.com")
            if completes {
                _ = try await adapter.callbackFlow(callback)
                try await adapter.updatePassword("offline-new-password")
            } else { try await adapter.cancelRecovery() }
            _ = try await adapter.signIn(email: "player@example.com", password: "offline-test-password")
            XCTAssertEqual(try store.read()?.phase, .cancelled)
            let token = try await adapter.onboardingToken(userID: transport.id)
            XCTAssertEqual(token, "offline-access")
            let restored = try await adapter.restoreFlow()
            XCTAssertEqual(restored, .verified(transport.id))
            do { _ = try await adapter.callbackFlow(callback); XCTFail("Cancelled recovery callback must remain invalid") }
            catch { XCTAssertEqual(error as? AuthenticationFailure, .expired) }
        }
    }
    private func make(_ transport: RecoveryTransport, _ storage: MemoryRecoveryStorage, _ store: RecoveryIntentStore, verifiedID: UUID) -> SupabaseSessionAuthenticator {
        let client = AuthClient(configuration: .init(url: URL(string: "https://offline.invalid/auth/v1")!, flowType: .pkce,
            redirectToURL: AuthCallback.url, storageKey: "offline.auth", localStorage: storage,
            fetch: { try await transport.respond($0) }, autoRefreshToken: false))
        return SupabaseSessionAuthenticator(auth: client, recovery: store, verifyToken: { _ in verifiedID })
    }
}
private actor RecoveryTransport {
    nonisolated let id = UUID()
    var challenge: String?
    var tokenRequests = 0
    var updateRequests = 0
    private var signupError: String?
    func setSignupError(_ code: String?) { signupError = code }
    var samePassword = false
    func setSamePassword(_ value: Bool) { samePassword = value }
    var updateFailure = false
    var logoutFailure = false
    func setUpdateFailure(_ value: Bool) { updateFailure = value }
    func setLogoutFailure(_ value: Bool) { logoutFailure = value }
    func respond(_ request: URLRequest) throws -> (Data, URLResponse) {
        let url = request.url!
        var object: [String: Any] = [:]
        let user: [String: Any] = ["id": id.uuidString, "app_metadata": [:], "user_metadata": [:], "aud": "authenticated",
            "email": "player@example.com", "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z",
            "email_confirmed_at": "2026-01-01T00:00:00Z", "is_anonymous": false]
        let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
        if url.lastPathComponent == "recover" {
            challenge = body["code_challenge"] as? String
            guard challenge != nil, body["code_challenge_method"] as? String == "s256" else { throw URLError(.badServerResponse) }
        } else if url.lastPathComponent == "signup", let signupError {
            let payload = try JSONSerialization.data(withJSONObject: ["code": signupError, "msg": "Offline rejection"])
            return (payload, HTTPURLResponse(url: url, statusCode: 422, httpVersion: nil,
                headerFields: ["Content-Type": "application/json", "X-Supabase-Api-Version": "2024-01-01"])!)
        } else if url.lastPathComponent == "token" || url.lastPathComponent == "signup" {
            tokenRequests += 1
            if URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains(URLQueryItem(name: "grant_type", value: "pkce")) == true {
                guard let verifier = body["code_verifier"] as? String else { throw URLError(.badServerResponse) }
                let encoded = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
                    .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
                guard challenge == encoded else { throw URLError(.badServerResponse) }
            }
            object = ["access_token": "offline-access", "refresh_token": "offline-refresh", "token_type": "bearer", "expires_in": 3600,
                "expires_at": Date().addingTimeInterval(3600).timeIntervalSince1970, "user": user]
        } else if url.lastPathComponent == "user" {
            updateRequests += 1
            if samePassword {
                return (Data(#"{"code":"same_password","msg":"New password should be different from the old password."}"#.utf8),
                    HTTPURLResponse(url: url, statusCode: 422, httpVersion: nil, headerFields: ["Content-Type": "application/json", "X-Supabase-Api-Version": "2024-01-01"])!)
            }
            if updateFailure { throw URLError(.notConnectedToInternet) }
            object = user
        } else if url.lastPathComponent == "logout", logoutFailure { throw URLError(.notConnectedToInternet) }
        return (try JSONSerialization.data(withJSONObject: object), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
    }
}
