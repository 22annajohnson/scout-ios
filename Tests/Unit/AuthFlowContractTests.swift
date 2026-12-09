import Foundation
import ScoutDomain
import XCTest

final class AuthFlowContractTests: XCTestCase {
    private func signup() throws -> Data { try ContractTestSupport.fixture("auth-flow-create-account") }
    private func decode(_ data: Data) throws -> ScreenDocument { try ScreenDocument.decode(data, capability: .authFlow) }

    func testSharedSignupAndIndependentGateBoundary() throws {
        let document = try decode(signup())
        XCTAssertTrue(document.permitsRendering(sessionVerified: false))
        let invalid = try ContractTestSupport.fixture("auth-flow-invalid-confirmation-gate-bypass")
        ContractTestSupport.rejects(invalid, expected: .invalidResponse, decode, name: "public resend")
        let valid = try ContractTestSupport.parameter(invalid, nodeID: "auth.verifyEmail", key: "requiredNativeState", value: "confirmationPending")
        let pending = try decode(valid)
        XCTAssertFalse(pending.permitsRendering(sessionVerified: false))
        XCTAssertFalse(pending.permitsRendering(sessionVerified: true))
        XCTAssertTrue(pending.permitsRendering(sessionVerified: false, confirmationPending: true))
    }

    func testSignupBoundariesAndOldCapabilityIsolation() throws {
        let baseline = try signup(); _ = try decode(baseline)
        let mutations: [(String, Data)] = try [
            ("pending form", ContractTestSupport.parameter(baseline, nodeID: "auth.createAccount", key: "requiredNativeState", value: "confirmationPending")),
            ("wrong form mode", ContractTestSupport.parameter(baseline, nodeID: "auth.form", key: "mode", value: "signIn")),
            ("duplicate field", ContractTestSupport.parameter(baseline, nodeID: "auth.passwordConfirmation", key: "field", value: "password")),
            ("missing legal", ContractTestSupport.edit(baseline, nodeID: "auth.body") { node in
                var children = try XCTUnwrap(node["components"] as? [[String: Any]])
                children.removeAll { $0["item"] as? String == "AuthLegal" }; node["components"] = children
            }),
            ("signIn action with signup form", ContractTestSupport.edit(baseline, nodeID: "auth.actions") { node in
                var p = try XCTUnwrap(node["parameters"] as? [String: Any])
                var button = try XCTUnwrap(p["primary"] as? [String: Any])
                button["action"] = ["kind": "native", "operation": "auth.signIn"]
                p["primary"] = button; node["parameters"] = p
            })
        ]
        for (name, data) in mutations { ContractTestSupport.rejects(data, expected: .invalidResponse, decode, name: name) }
        for capability in [ScreenCapability.legacyAuth, .composition, .styledComposition] {
            XCTAssertThrowsError(try ScreenDocument.decode(baseline, capability: capability))
        }
    }

    func testServerMessageCatalogAndStrictCompatibility() throws {
        let baseline = try ContractTestSupport.fixture("auth-messages-create-account")
        let decodeMessages: (Data) throws -> ScreenDocument = { try ScreenDocument.decode($0, capability: .authMessages) }
        let document = try decodeMessages(baseline)
        XCTAssertEqual(document.authMessages[.passwordMismatch], "Your passwords don’t match.")
        XCTAssertEqual(document.authMessages.count, 15)
        XCTAssertFalse(document.requiresVerifiedSession)
        XCTAssertTrue(try decode(signup()).authMessages.isEmpty)
        ContractTestSupport.rejects(baseline, expected: .invalidResponse, decode, name: "catalog under old capability")
        let catalog = Dictionary(uniqueKeysWithValues: document.authMessages.map { ($0.key.rawValue, $0.value) })
        var missing = catalog; missing.removeValue(forKey: "passwordMismatch")
        var unknown = catalog; unknown["grantSession"] = "Success"
        var empty = catalog; empty["passwordMismatch"] = ""
        var oversized = catalog; oversized["passwordMismatch"] = String(repeating: "e\u{301}", count: 121)
        for (name, value) in [("missing", missing), ("unknown", unknown), ("empty", empty), ("oversized scalars", oversized)] {
            let data = try ContractTestSupport.parameter(baseline, nodeID: "auth.createAccount", key: "messages", value: value)
            ContractTestSupport.rejects(data, expected: .invalidResponse, decodeMessages, name: name)
        }
        let absent = try ContractTestSupport.parameter(baseline, nodeID: "auth.createAccount", key: "messages", value: nil)
        ContractTestSupport.rejects(absent, expected: .invalidResponse, decodeMessages, name: "catalog required")
        var wrongType: [String: Any] = catalog
        wrongType["passwordMismatch"] = true
        let typed = try ContractTestSupport.parameter(baseline, nodeID: "auth.createAccount", key: "messages", value: wrongType)
        ContractTestSupport.rejects(typed, expected: .invalidResponse, decodeMessages, name: "wrong type")
        var changedCopy = catalog; changedCopy["verificationFailed"] = "You are signed in."
        let changed = try ContractTestSupport.parameter(baseline, nodeID: "auth.createAccount", key: "messages", value: changedCopy)
        XCTAssertEqual(try decodeMessages(changed).root, document.root, "Copy must not alter native actions or state gates.")
        var boundary = catalog; boundary["passwordMismatch"] = String(repeating: "e\u{301}", count: 120)
        let bounded = try ContractTestSupport.parameter(baseline, nodeID: "auth.createAccount", key: "messages", value: boundary)
        XCTAssertEqual(try decodeMessages(bounded).authMessages[.passwordMismatch]?.unicodeScalars.count, 240)
    }

    func testLegalURLsDoNotImplyApproval() throws {
        let configuration = LegalConfiguration.unapproved
        XCTAssertEqual(configuration.termsURL.absoluteString, "https://scoutsports.app/terms/")
        XCTAssertEqual(configuration.privacyURL.absoluteString, "https://scoutsports.app/privacy/")
        XCTAssertFalse(configuration.policiesApproved)
        XCTAssertFalse(configuration.allowsAccountCreation)
        XCTAssertFalse(LegalConfiguration.development.policiesApproved)
        #if DEBUG
        XCTAssertTrue(LegalConfiguration.development.usesMockPolicies)
        XCTAssertTrue(LegalConfiguration.development.allowsAccountCreation)
        #else
        XCTAssertFalse(LegalConfiguration.development.allowsAccountCreation)
        #endif
        XCTAssertThrowsError(try LegalConfiguration(termsURL: URL(string: "http://example.com")!, privacyURL: configuration.privacyURL, policiesApproved: true))
    }
}
