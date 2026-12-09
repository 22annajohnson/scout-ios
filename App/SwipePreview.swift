#if DEBUG
import Foundation
import ScoutDomain
import ScoutFeatures
import SwiftUI

/// Explicit offline UI test mode. It never writes to the development service.
struct SwipePreview: View {
    let userID = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    private let provider = SwipePreviewProvider()
    var body: some View {
        ScoutMainTabs(userID: userID, provider: provider, forceReduceMotion: ProcessInfo.processInfo.arguments.contains("--swipe-reduce-motion"), signOut: {})
    }
}
private actor SwipePreviewProvider: SwipeProviding {
    var saved: Set<UUID> = []
    var receipts: [UUID: SwipeReceipt] = [:]
    var attempts = 0
    func load(userID: UUID) async throws -> SwipeDeck {
        guard let url = Bundle.main.url(forResource: "swipe-deck", withExtension: "json") else { throw ScreenFailure.configuration }
        var object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        var result = object["result"] as! [String: Any]
        let original = (result["candidates"] as! [[String: Any]])[0]
        // Distinct data cases reuse one independently authored compatibility example.
        var candidates: [[String: Any]] = []
        for index in 1...3 {
            let id = String(format: "20000000-0000-4000-8000-%012d", index)
            if saved.contains(UUID(uuidString: id)!) { continue }
            var candidate = original
            candidate["candidateId"] = id
            var screen = candidate["screen"] as! [String: Any]
            var root = (screen["components"] as! [[String: Any]])[0]
            var parameters = root["parameters"] as! [String: Any]; parameters["candidateId"] = id; root["parameters"] = parameters
            var children = root["components"] as! [[String: Any]]
            if let galleryIndex = children.firstIndex(where: { $0["item"] as? String == "PhotoGallery" }) {
                var gallery = children[galleryIndex]
                var galleryParameters = gallery["parameters"] as! [String: Any]
                galleryParameters["photos"] = (1...2).map { photo in
                    ["id": String(format: "30000000-0000-4000-8000-%012d", photo), "accessibilityLabel": "Development photo \(photo)"]
                }
                gallery["parameters"] = galleryParameters; children[galleryIndex] = gallery
            }
            root["components"] = children
            screen["components"] = [root]; candidate["screen"] = screen; candidates.append(candidate)
        }
        result["candidates"] = candidates; object["result"] = result
        return try SwipeDeck.decode(JSONSerialization.data(withJSONObject: object), userID: userID)
    }
    func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        if let receipt = receipts[mutation.idempotencyKey] { return receipt }
        attempts += 1
        try await Task.sleep(for: .milliseconds(ProcessInfo.processInfo.arguments.contains("--swipe-slow") ? 3000 : 300))
        if ProcessInfo.processInfo.arguments.contains("--swipe-failure") && attempts == 1 { throw ScreenFailure.unavailable }
        let value: [String: Any] = ["version": 1, "requestId": "offline-preview", "result": ["userId": userID.uuidString.lowercased(), "candidateId": mutation.candidateID.uuidString.lowercased(), "idempotencyKey": mutation.idempotencyKey.uuidString.lowercased(), "decision": mutation.decision.rawValue, "outcome": "saved", "matchStatus": "notSupported"]]
        let receipt = try SwipeReceipt.decode(JSONSerialization.data(withJSONObject: value), userID: userID, mutation: mutation)
        saved.insert(mutation.candidateID); receipts[mutation.idempotencyKey] = receipt
        return receipt
    }
    func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data { throw ScreenFailure.unavailable }
}
#endif
