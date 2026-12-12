import Foundation
import ScoutData
import ScoutDomain
import UIKit
import XCTest

/// Explicit loopback-only opt-in against fictional profiles; never exports credentials or tokens.
final class LiveMatchIntegrationTests: XCTestCase {
    func testStoredSessionMatchInboxAndBothDeliveryRoles() async throws {
        let file = URL(fileURLWithPath: "/private/tmp/scout-match-integration.json")
        guard FileManager.default.fileExists(atPath: file.path) else { throw XCTSkip("Local match integration not requested.") }
        struct Check: Decodable { let backendURL: URL; let saveLocalLike: Bool }
        let check = try JSONDecoder().decode(Check.self, from: Data(contentsOf: file))
        guard check.backendURL.scheme == "http", check.backendURL.host == "127.0.0.1" else { return XCTFail("Only isolated loopback service is permitted") }
        let service = try SupabaseSessionAuthenticator(projectURL: URL(string: "https://lrcpifrphqymisfdltue.supabase.co")!, publishableKey: "sb_publishable_JvxJ6b5ZUWTqmr5Bo3Zaqw_uJNC7jd7", backendURL: check.backendURL)
        guard let actor = try await service.restore() else { throw XCTSkip("Sign in directly in the app; no stored session.") }
        let provider = try service.swipeProvider(baseURL: check.backendURL)
        let page = try await provider.matches(userID: actor, cursor: nil, focus: nil)
        let earlier = try XCTUnwrap(page.notifications.first)
        XCTAssertFalse(earlier.celebrationPending)
        XCTAssertTrue(earlier.unread)
        let focused = try await provider.matches(userID: actor, cursor: nil, focus: earlier.id)
        XCTAssertEqual(focused.events.first?.id, earlier.id)
        if let photoID = earlier.photoID {
            let jpeg = try await provider.matchPhoto(photoID, matchID: earlier.matchID, userID: actor)
            XCTAssertNotNil(UIImage(data: jpeg))
        }
        try await provider.acknowledge(earlier.id, kind: .banner, userID: actor)
        let afterBanner = try await provider.match(earlier.matchID, userID: actor)
        XCTAssertFalse(afterBanner.bannerPending)
        XCTAssertTrue(afterBanner.unread)
        XCTAssertFalse(afterBanner.celebrationPending)
        try await provider.acknowledge(earlier.id, kind: .inbox, userID: actor)
        var evidence: [String: Any] = ["earlierBannerSeparateFromUnread": true, "participantPhotoVerified": earlier.photoID != nil, "actionsSubmitted": 0]
        if check.saveLocalLike {
            let deck = try await provider.load(userID: actor)
            let candidate = try XCTUnwrap(deck.candidates.first { $0.incomingLike })
            guard case .card(_, development: true) = candidate.root.content else { return XCTFail("Requires labelled fictional profile") }
            let mutation = SwipeMutation(candidateID: candidate.id, decision: .like)
            let receipt = try await provider.submit(mutation, userID: actor)
            let replay = try await provider.submit(mutation, userID: actor)
            XCTAssertEqual(receipt, replay)
            let matchID = try XCTUnwrap(receipt.matchID)
            let completing = try await provider.match(matchID, userID: actor)
            XCTAssertEqual(completing.peerID, candidate.id)
            XCTAssertTrue(completing.celebrationPending)
            XCTAssertFalse(completing.bannerPending)
            try await provider.acknowledge(completing.id, kind: .celebration, userID: actor)
            let afterCelebration = try await provider.match(matchID, userID: actor)
            XCTAssertFalse(afterCelebration.celebrationPending)
            let duplicate = try await provider.submit(.init(candidateID: candidate.id, decision: .like), userID: actor)
            XCTAssertNil(duplicate.matchID)
            evidence["actionsSubmitted"] = 1
            evidence["completingMatchID"] = matchID.uuidString.lowercased()
            evidence["sameKeyReplayAndNewKeyNoCelebration"] = true
        }
        let output = URL(fileURLWithPath: "/private/tmp/scout-match-integration-evidence.json")
        try JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys]).write(to: output, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: output.path)
    }
}
