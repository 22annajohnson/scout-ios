import Foundation
import ScoutDomain
import XCTest

final class RecoveryContractTests: XCTestCase {
    private func decode(_ data: Data) throws -> ScreenDocument { try ScreenDocument.decode(data, capability: .recovery) }
    func testSharedRecoveryRequiresNativeAuthorization() throws {
        let data = try ContractTestSupport.fixture("recovery-new-password")
        let document = try decode(data)
        XCTAssertEqual(document.authMessages.count, 20)
        XCTAssertFalse(document.permitsRendering(sessionVerified: false))
        XCTAssertFalse(document.permitsRendering(sessionVerified: true))
        XCTAssertFalse(document.permitsRendering(sessionVerified: false, recoveryState: .resetRequested))
        XCTAssertTrue(document.permitsRendering(sessionVerified: false, recoveryState: .passwordRecovery))
        ContractTestSupport.rejects(try ContractTestSupport.fixture("recovery-invalid-public-password-update"), expected: .invalidResponse, decode, name: "public password update")
        for capability in [ScreenCapability.legacyAuth, .composition, .styledComposition, .authFlow, .authMessages] {
            XCTAssertThrowsError(try ScreenDocument.decode(data, capability: capability))
        }
    }
    func testRecoveryFormAndCatalogMutationsFailForTheirIntendedBoundary() throws {
        let data = try ContractTestSupport.fixture("recovery-new-password")
        _ = try decode(data)
        let mutations: [(String, Data)] = try [
            ("wrong gate", ContractTestSupport.parameter(data, nodeID: "auth.newPassword", key: "requiredNativeState", value: "resetRequested")),
            ("wrong mode", ContractTestSupport.parameter(data, nodeID: "auth.form", key: "mode", value: "signIn")),
            ("duplicate password", ContractTestSupport.parameter(data, nodeID: "auth.passwordConfirmation", key: "field", value: "password")),
            ("missing catalog", ContractTestSupport.parameter(data, nodeID: "auth.newPassword", key: "messages", value: nil)),
            ("unsafe operation", ContractTestSupport.edit(data, nodeID: "auth.actions") { node in
                var p = try XCTUnwrap(node["parameters"] as? [String: Any])
                var button = try XCTUnwrap(p["primary"] as? [String: Any])
                button["action"] = ["kind": "native", "operation": "auth.signIn"]
                p["primary"] = button; node["parameters"] = p
            })
        ]
        for (name, mutation) in mutations { ContractTestSupport.rejects(mutation, expected: .invalidResponse, decode, name: name) }
    }
}
