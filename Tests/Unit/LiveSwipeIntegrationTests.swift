import Foundation
import ScoutData
import ScoutDomain
import XCTest
import UIKit

/// Explicit local opt-in; restores an existing native session. GETs by default;
/// an optional saved decision is restricted to a labelled fictional profile on loopback.
/// Neither credentials nor bearer tokens are read from files or written to evidence.
final class LiveSwipeIntegrationTests: XCTestCase {
    func testStoredSessionCanLoadPrivateCandidatePhotos() async throws {
        let configuration = URL(fileURLWithPath: "/private/tmp/scout-swipe-readonly-check.json")
        guard FileManager.default.fileExists(atPath: configuration.path) else { throw XCTSkip("Read-only swipe integration not requested.") }
        struct Check: Decodable { let backendURL: URL; let sessionOnly: Bool; let saveLocalDevelopmentDecision: Bool?; let expectMatch: Bool?; let expectPortableInbox: Bool? }
        let check = try JSONDecoder().decode(Check.self, from: Data(contentsOf: configuration))
        let service = try SupabaseSessionAuthenticator(
            projectURL: URL(string: "https://lrcpifrphqymisfdltue.supabase.co")!,
            publishableKey: "sb_publishable_JvxJ6b5ZUWTqmr5Bo3Zaqw_uJNC7jd7",
            backendURL: check.backendURL)
        guard let identity = try await service.restore() else { throw XCTSkip("No stored confirmed development session; sign in directly in the app.") }
        var evidence: [String: Any] = ["verifiedUserID": identity.uuidString.lowercased(), "sessionVerified": true, "actionsSubmitted": 0]
        if !check.sessionOnly {
            let provider = try service.swipeProvider(baseURL: check.backendURL)
            if check.expectPortableInbox == true {
                let page = try await provider.matches(userID: identity, cursor: nil, focus: nil)
                func flatten(_ node: MatchInboxNode) -> [MatchInboxNode] { [node] + node.children.flatMap(flatten) }
                let nodes = flatten(page.root)
                XCTAssertTrue(nodes.contains { if case .portable(.notice) = $0.content { return true }; return false })
                XCTAssertTrue(nodes.contains { if case .portable(.stats) = $0.content { return true }; return false })
                XCTAssertTrue(nodes.contains { if case .row = $0.content { return true }; return false })
                evidence["backendComposedPortableInbox"] = true
                evidence["inboxEvents"] = page.events.count
            }
            let deck = try await provider.load(userID: identity)
            XCTAssertFalse(deck.candidates.isEmpty, "Controlled development candidates must be seeded for this check.")
            var checked = 0
            for candidate in deck.candidates {
                for node in candidate.root.children {
                    if case .gallery(let photos, _) = node.content {
                        for photo in photos {
                            let bytes = try await provider.photo(photo.id, candidateID: candidate.id, userID: identity)
                            XCTAssertTrue(bytes.starts(with: [0xff, 0xd8]))
                            XCTAssertNotNil(UIImage(data: bytes), "Private JPEG must decode for native rendering.")
                            XCTAssertLessThanOrEqual(bytes.count, 2_097_152)
                            checked += 1
                        }
                    }
                }
            }
            evidence["candidates"] = deck.candidates.count; evidence["jpegPhotos"] = checked
            if check.saveLocalDevelopmentDecision == true {
                guard check.backendURL.scheme == "http", check.backendURL.host == "127.0.0.1",
                      let candidate = deck.candidates.first,
                      case .card(_, development: true) = candidate.root.content else {
                    return XCTFail("Saving is permitted only for a fictional profile on the isolated loopback BFF.")
                }
                let mutation = SwipeMutation(candidateID: candidate.id, decision: .like)
                let receipt = try await provider.submit(mutation, userID: identity)
                let replay = try await provider.submit(mutation, userID: identity)
                XCTAssertEqual(receipt, replay)
                if check.expectMatch == true {
                    XCTAssertTrue(candidate.incomingLike)
                    XCTAssertNotNil(receipt.matchID)
                    evidence["confirmedMutualMatch"] = receipt.matchID != nil
                }
                let next = try await provider.load(userID: identity)
                XCTAssertFalse(next.candidates.contains(where: { $0.id == candidate.id }))
                evidence["actionsSubmitted"] = 1; evidence["retryReceiptMatched"] = true
                evidence["remainingCandidates"] = next.candidates.count
            }
        }
        let output = URL(fileURLWithPath: "/private/tmp/scout-swipe-readonly-evidence.json")
        try JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys]).write(to: output, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: output.path)
    }
}
