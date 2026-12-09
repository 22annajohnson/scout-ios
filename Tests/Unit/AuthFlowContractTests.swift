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
