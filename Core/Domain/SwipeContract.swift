import Foundation
import CoreFoundation

public enum SwipeMessage: String, CaseIterable, Sendable {
    case title, hint, loading, emptyTitle, emptyDetail, loadFailed, actionFailed, retry, pass, like, saving
    case passFeedback, likeFeedback, photoUnavailable, previousPhoto, nextPhoto, boostUnavailable
    case queueStorageFailed, pendingSaves, retryPending, matchPending, matchConfirmed, matchFailed, keepSwiping, discardPending
    public var fallback: String {
        switch self {
        case .queueStorageFailed: "Your choice couldn't be saved on this device. Please try again."
        case .pendingSaves: "Your choices are waiting to sync."
        case .retryPending: "Retry saving"
        case .matchPending: "Your match is waiting for confirmation."
        case .matchConfirmed: "You're a match."
        case .matchFailed: "Your match couldn't be confirmed."
        case .keepSwiping: "Keep swiping"
        case .discardPending: "Dismiss rejected choice"
        case .title: "Find your next player"
        case .hint: "Tap photos to browse. Scroll for details. Swipe left to pass or right to like."
        case .loading: "Finding players"
        case .emptyTitle: "You're all caught up"
        case .emptyDetail: "Check back for more players."
        case .loadFailed: "Players couldn't be loaded. Try again."
        case .actionFailed: "Your choice wasn't confirmed. Retry to save it."
        case .retry: "Retry"
        case .pass: "Pass"
        case .like: "Like"
        case .saving: "Saving your choice"
        case .passFeedback: "PASS"
        case .likeFeedback: "LIKE"
        case .photoUnavailable: "Photo unavailable"
        case .previousPhoto: "Previous photo"
        case .nextPhoto: "Next photo"
        case .boostUnavailable: "Boost is not available yet"
        }
    }
}
public struct SwipePhoto: Equatable, Sendable, Identifiable { public let id: UUID; public let accessibilityLabel: String
    public init(id: UUID, accessibilityLabel: String) { self.id = id; self.accessibilityLabel = accessibilityLabel }
}
public struct SwipeIdentity: Equatable, Sendable {
    public let name: String; public let age: Int; public let introduction: String?; public let sportLabel: String; public let levelLabel: String?
}
public struct SwipeTrait: Equatable, Sendable {
    public let label: String; public let descriptor: String; public let value: Double; public let accent: String
}
public struct SwipeVibe: Equatable, Sendable {
    public let eyebrow: String; public let title: String; public let detail: String
    public let traitsHeading: String?; public let basis: String?; public let traits: [SwipeTrait]
}
public struct SwipeStat: Equatable, Sendable {
    public let id, label, value: String
}
public struct SwipeIconRow: Equatable, Sendable {
    public let id, title, detail: String
}
public struct SwipeNode: Equatable, Sendable, Identifiable {
    public indirect enum Content: Equatable, Sendable {
        case portable(PortableComponent)
        case card(UUID, development: Bool)
        case gallery([SwipePhoto], distance: String?)
        case identity(SwipeIdentity)
        case vibe(SwipeVibe)
        case text(String, role: String)
        case stack(spacing: Int)
        case stats([SwipeStat])
        case iconRows([SwipeIconRow])
        case availability(SwipeAvailability)
    }
    public let id: String
    public let content: Content
    public let presentation: ComponentPresentation
    public let children: [SwipeNode]
}
public struct SwipeCandidate: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let root: SwipeNode
    public let incomingLike: Bool
    public let matchPresentation: SwipeMatchNode
}
public struct SwipeDeck: Equatable, Sendable {
    public private(set) var expansionMiles: Int? = nil
    public private(set) var savedMiles: Int? = nil
    public func offeringExpansion(_ header: String?, saved: String? = nil) -> Self {
        var result = self
        if let saved, let miles = Int(saved), (1...62).contains(miles) { result.savedMiles = miles }
        result.expansionMiles = candidates.isEmpty && header == "62" && result.savedMiles != 62 ? 62 : nil
        return result
    }
    public let userID: UUID
    public let candidates: [SwipeCandidate]
    public let messages: [SwipeMessage: String]
    public static func decode(_ data: Data, userID: UUID, portable: Bool = false) throws -> Self {
        let result = try SwipeJSON.envelope(data, payload: "result")
        try SwipeJSON.keys(result, required: ["userId", "candidates", "messages"])
        guard try SwipeJSON.uuid(result["userId"]) == userID else { throw ScreenFailure.unauthorized }
        let rawMessages = try SwipeJSON.object(result["messages"])
        try SwipeJSON.keys(rawMessages, required: Set(SwipeMessage.allCases.map(\.rawValue)))
        var messages: [SwipeMessage: String] = [:]
        for key in SwipeMessage.allCases { messages[key] = try SwipeJSON.string(rawMessages[key.rawValue], max: 240) }
        let candidates = try SwipeJSON.array(result["candidates"], min: 0, max: 10).map { raw -> SwipeCandidate in
            let candidate = try SwipeJSON.object(raw)
            try SwipeJSON.keys(candidate, required: ["candidateId", "screen", "incomingLike", "matchPresentation"])
            let id = try SwipeJSON.uuid(candidate["candidateId"])
            guard id != userID else { throw ScreenFailure.invalidResponse }
            let rawRoot = try SwipeJSON.document(candidate["screen"])
            var parser = SwipeTreeParser(portable: portable, candidateID: id)
            let root = try parser.node(rawRoot, parent: nil, depth: 1)
            let photos = root.children.flatMap { child -> [UUID] in
                if case .gallery(let photos, _) = child.content { return photos.map(\.id) }; return []
            }
            return try SwipeCandidate(id: id, root: root, incomingLike: SwipeJSON.boolean(candidate["incomingLike"]),
                                      matchPresentation: SwipeMatchNode.decode(candidate["matchPresentation"], candidateID: id, photos: Set(photos), portable: portable))
        }
        guard Set(candidates.map(\.id)).count == candidates.count else { throw ScreenFailure.invalidResponse }
        return .init(userID: userID, candidates: candidates, messages: messages)
    }
}
public struct SwipeMutation: Equatable, Sendable, Codable {
    // Local delivery metadata only. The action JSON remains unchanged.
    public var expandedMiles: Int? = nil
    public let idempotencyKey: UUID
    public let candidateID: UUID
    public let decision: SwipeDecision
    public init(candidateID: UUID, decision: SwipeDecision, idempotencyKey: UUID = UUID()) {
        self.candidateID = candidateID; self.decision = decision; self.idempotencyKey = idempotencyKey
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        idempotencyKey = try SwipeJSON.uuid(c.decode(String.self, forKey: .idempotencyKey))
        candidateID = try SwipeJSON.uuid(c.decode(String.self, forKey: .candidateId))
        decision = try c.decode(SwipeDecision.self, forKey: .decision)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(idempotencyKey.uuidString.lowercased(), forKey: .idempotencyKey)
        try c.encode(candidateID.uuidString.lowercased(), forKey: .candidateId)
        try c.encode(decision, forKey: .decision)
    }
    enum CodingKeys: String, CodingKey { case idempotencyKey, candidateId, decision }
}
public struct SwipeReceipt: Equatable, Sendable {
    public let userID: UUID
    public let mutation: SwipeMutation
    public let matchID: UUID?
    public static func decode(_ data: Data, userID: UUID, mutation: SwipeMutation) throws -> Self {
        let value = try SwipeJSON.envelope(data, payload: "result")
        try SwipeJSON.keys(value, required: ["userId", "idempotencyKey", "candidateId", "decision", "outcome", "matchStatus", "matchId"])
        guard try SwipeJSON.uuid(value["userId"]) == userID else { throw ScreenFailure.unauthorized }
        guard try SwipeJSON.uuid(value["idempotencyKey"]) == mutation.idempotencyKey,
              try SwipeJSON.uuid(value["candidateId"]) == mutation.candidateID,
              value["decision"] as? String == mutation.decision.rawValue,
              value["outcome"] as? String == "saved" else { throw ScreenFailure.invalidResponse }
        let matchID: UUID?
        if value["matchStatus"] as? String == "matched" {
            guard mutation.decision == .like else { throw ScreenFailure.invalidResponse }
            matchID = try SwipeJSON.uuid(value["matchId"])
        } else {
            guard value["matchStatus"] as? String == "none", value["matchId"] is NSNull else { throw ScreenFailure.invalidResponse }
            matchID = nil
        }
        return .init(userID: userID, mutation: mutation, matchID: matchID)
    }
}
public struct SwipeServiceError: Error, Equatable, Sendable {
    public let code: String; public let message: String; public let retryable: Bool
    public static func decode(_ data: Data) throws -> Self {
        let value = try SwipeJSON.envelope(data, payload: "error")
        try SwipeJSON.keys(value, required: ["code", "message", "retryable"])
        let code = try SwipeJSON.string(value["code"], max: 80)
        guard ["invalid_input", "unsupported_capability", "onboarding_required", "profile_required", "candidate_unavailable", "photo_not_found", "idempotency_conflict", "already_actioned", "storage_unavailable", "unauthenticated", "forbidden", "provider_unavailable"].contains(code) else { throw ScreenFailure.unsupported }
        return try .init(code: code, message: SwipeJSON.string(value["message"], max: 240), retryable: SwipeJSON.boolean(value["retryable"]))
    }
}
public protocol SwipeProviding: Sendable {
    var pendingStore: any SwipePendingStoring { get }
    func load(userID: UUID) async throws -> SwipeDeck
    func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt
    func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data
}

private struct SwipeTreeParser {
    var portable = false
    let candidateID: UUID
    var ids: Set<String> = []
    var singletons: Set<String> = []
    mutating func node(_ raw: Any, parent: String?, depth: Int) throws -> SwipeNode {
        guard depth <= 6, ids.count < 100 else { throw ScreenFailure.invalidResponse }
        let value = try SwipeJSON.object(raw)
        let item = try SwipeJSON.string(value["item"], max: 80)
        if portable, PresentationRegistry.accepts(item, parent: parent) {
            let shared = try PresentationRegistry.decode(value)
            guard ids.insert(shared.id).inserted else { throw ScreenFailure.invalidResponse }
            var children: [SwipeNode] = []
            for child in shared.children { children.append(try node(child, parent: "Stack", depth: depth + 1)) }
            return .init(id: shared.id, content: .portable(shared.component), presentation: shared.style, children: children)
        }
        let container = ["SwipeCard", "PhotoGallery", "Stack"].contains(item)
        try SwipeJSON.keys(value, required: container ? ["id", "item", "version", "parameters", "components"] : ["id", "item", "version", "parameters"], optional: ["presentation"])
        let allowed: Set<String>
        switch parent {
        case nil: allowed = ["SwipeCard"]
        case "SwipeCard": allowed = ["PhotoGallery", "ProfileIdentity", "MatchVibe", "Text", "Stack", "StatGrid", "IconRows", "AvailabilityOverlap"]
        case "Stack": allowed = ["ProfileIdentity", "MatchVibe", "Text", "Stack", "StatGrid", "IconRows", "AvailabilityOverlap"]
        case "PhotoGallery": allowed = ["ProfileIdentity"]
        default: allowed = []
        }
        guard allowed.contains(item) else { throw ScreenFailure.unsupported }
        let id = try SwipeJSON.identifier(value["id"])
        guard ids.insert(id).inserted else { throw ScreenFailure.invalidResponse }
        if ["PhotoGallery", "ProfileIdentity", "MatchVibe"].contains(item) {
            guard singletons.insert(item).inserted else { throw ScreenFailure.invalidResponse }
        }
        _ = try SwipeJSON.integer(value["version"], range: 1...1)
        let p = try SwipeJSON.object(value["parameters"])
        let content: SwipeNode.Content
        switch item {
        case "SwipeCard":
            try SwipeJSON.keys(p, required: ["candidateId", "requiredNativeState", "developmentProfile", "passAction", "likeAction"])
            guard try SwipeJSON.uuid(p["candidateId"]) == candidateID, p["requiredNativeState"] as? String == "sessionVerified" else { throw ScreenFailure.invalidResponse }
            for decision in ["pass", "like"] {
                let action = try SwipeJSON.object(p[decision + "Action"])
                try SwipeJSON.keys(action, required: ["kind", "operation"])
                guard action["kind"] as? String == "submit", action["operation"] as? String == decision else { throw ScreenFailure.unsupported }
            }
            content = try .card(candidateID, development: SwipeJSON.boolean(p["developmentProfile"]))
        case "PhotoGallery":
            try SwipeJSON.keys(p, required: ["photos"], optional: ["distanceLabel"])
            let photos = try SwipeJSON.array(p["photos"], min: 1, max: 3).map { raw -> SwipePhoto in
                let photo = try SwipeJSON.object(raw); try SwipeJSON.keys(photo, required: ["id", "accessibilityLabel"])
                return try .init(id: SwipeJSON.uuid(photo["id"]), accessibilityLabel: SwipeJSON.string(photo["accessibilityLabel"], max: 240))
            }
            guard Set(photos.map(\.id)).count == photos.count else { throw ScreenFailure.invalidResponse }
            content = try .gallery(photos, distance: SwipeJSON.optionalString(p["distanceLabel"], max: 80))
        case "ProfileIdentity":
            try SwipeJSON.keys(p, required: ["name", "age", "sportLabel"], optional: ["introduction", "levelLabel"])
            content = try .identity(.init(name: SwipeJSON.string(p["name"], max: 80), age: SwipeJSON.integer(p["age"], range: 18...150), introduction: SwipeJSON.optionalString(p["introduction"], max: 240), sportLabel: SwipeJSON.string(p["sportLabel"], max: 80), levelLabel: SwipeJSON.optionalString(p["levelLabel"], max: 80)))
        case "MatchVibe":
            try SwipeJSON.keys(p, required: ["eyebrow", "title", "detail", "traits"], optional: ["traitsHeading", "basis"])
            let traits = try SwipeJSON.array(p["traits"], min: 0, max: 3).map { raw -> SwipeTrait in
                let t = try SwipeJSON.object(raw); try SwipeJSON.keys(t, required: ["label", "descriptor", "value", "accent"])
                let accent = try SwipeJSON.string(t["accent"], max: 80)
                guard ["mint", "blue", "violet"].contains(accent) else { throw ScreenFailure.unsupported }
                return try .init(label: SwipeJSON.string(t["label"], max: 80), descriptor: SwipeJSON.string(t["descriptor"], max: 80), value: SwipeJSON.number(t["value"], range: 0...5), accent: accent)
            }
            guard Set(traits.map(\.label)).count == traits.count else { throw ScreenFailure.invalidResponse }
            content = try .vibe(.init(eyebrow: SwipeJSON.string(p["eyebrow"], max: 80), title: SwipeJSON.string(p["title"], max: 80), detail: SwipeJSON.string(p["detail"], max: 240), traitsHeading: SwipeJSON.optionalString(p["traitsHeading"], max: 80), basis: SwipeJSON.optionalString(p["basis"], max: 240), traits: traits))
        case "Text":
            try SwipeJSON.keys(p, required: ["text", "role"])
            let role = try SwipeJSON.string(p["role"], max: 80)
            guard ["caption", "body", "headline", "label"].contains(role) else { throw ScreenFailure.unsupported }
            content = try .text(SwipeJSON.string(p["text"], max: 500), role: role)
        case "Stack":
            try SwipeJSON.keys(p, required: ["spacing"])
            guard let spacing = p["spacing"] as? String, let amount = ["compact": 8, "regular": 16, "spacious": 24][spacing] else { throw ScreenFailure.unsupported }
            content = .stack(spacing: amount)
        case "AvailabilityOverlap":
            guard value["presentation"] == nil else { throw ScreenFailure.invalidResponse }
            content = .availability(try SwipeAvailability.decode(p))
        case "StatGrid":
            try SwipeJSON.keys(p, required: ["columns", "items"])
            _ = try SwipeJSON.integer(p["columns"], range: 3...3)
            let items = try SwipeJSON.array(p["items"], min: 1, max: 3).map { raw -> SwipeStat in
                let item = try SwipeJSON.object(raw)
                try SwipeJSON.keys(item, required: ["id", "label", "value"])
                return try .init(id: SwipeJSON.identifier(item["id"]), label: SwipeJSON.string(item["label"], max: 80), value: SwipeJSON.string(item["value"], max: 80))
            }
            guard Set(items.map(\.id)).count == items.count else { throw ScreenFailure.invalidResponse }
            content = .stats(items)
        case "IconRows":
            try SwipeJSON.keys(p, required: ["rows"])
            let rows = try SwipeJSON.array(p["rows"], min: 1, max: 3).map { raw -> SwipeIconRow in
                let row = try SwipeJSON.object(raw)
                try SwipeJSON.keys(row, required: ["id", "icon", "title", "detail"])
                guard row["icon"] as? String == "shield" else { throw ScreenFailure.unsupported }
                return try .init(id: SwipeJSON.identifier(row["id"]), title: SwipeJSON.string(row["title"], max: 80), detail: SwipeJSON.string(row["detail"], max: 240))
            }
            guard Set(rows.map(\.id)).count == rows.count else { throw ScreenFailure.invalidResponse }
            content = .iconRows(rows)
        default: throw ScreenFailure.unsupported
        }
        let alias = ["StatGrid", "IconRows"].contains(item) ? "ProfileDetails" : item == "SwipeCard" ? "AuthScreen" : item == "Stack" ? "AuthStack" : "AuthIntroduction"
        let style = try ComponentPresentation.decode(value["presentation"], component: alias, onboarding: item == "Stack")
        var children: [SwipeNode] = []
        if container {
            let max = item == "SwipeCard" ? 16 : item == "Stack" ? 12 : 1
            for child in try SwipeJSON.array(value["components"], min: item == "PhotoGallery" ? 0 : 1, max: max) {
                children.append(try node(child, parent: item, depth: depth + 1))
            }
        }
        return .init(id: id, content: content, presentation: style, children: children)
    }
}
enum SwipeJSON {
    static func document(_ raw: Any?) throws -> Any {
        let screen = try object(raw)
        try keys(screen, required: ["version", "requestId", "template", "components"])
        _ = try integer(screen["version"], range: 1...1)
        _ = try string(screen["requestId"], max: 80)
        let template = try object(screen["template"])
        try keys(template, required: ["id", "revision"])
        _ = try identifier(template["id"])
        _ = try integer(template["revision"], range: 1...2_147_483_647)
        return try array(screen["components"], min: 1, max: 1)[0]
    }
    static func envelope(_ data: Data, payload: String, maximumBytes: Int = 524_288) throws -> [String: Any] {
        guard maximumBytes <= 1_048_576, data.count <= maximumBytes else { throw ScreenFailure.invalidResponse }
        let envelope = try object(JSONSerialization.jsonObject(with: data))
        try keys(envelope, required: ["version", "requestId", payload])
        _ = try integer(envelope["version"], range: 1...1)
        _ = try string(envelope["requestId"], max: 80)
        return try object(envelope[payload])
    }
    static func object(_ raw: Any?) throws -> [String: Any] { guard let v = raw as? [String: Any] else { throw ScreenFailure.invalidResponse }; return v }
    static func keys(_ raw: [String: Any], required: Set<String>, optional: Set<String> = []) throws {
        guard required.isSubset(of: Set(raw.keys)), Set(raw.keys).isSubset(of: required.union(optional)) else { throw ScreenFailure.invalidResponse }
    }
    static func string(_ raw: Any?, max: Int) throws -> String {
        guard let v = raw as? String, (1...max).contains(v.unicodeScalars.count) else { throw ScreenFailure.invalidResponse }; return v
    }
    static func optionalString(_ raw: Any?, max: Int) throws -> String? { guard let raw else { return nil }; return try string(raw, max: max) }
    static func identifier(_ raw: Any?) throws -> String {
        let v = try string(raw, max: 80)
        guard v.range(of: "^[a-z][a-zA-Z0-9_.-]{0,79}$", options: .regularExpression) != nil else { throw ScreenFailure.invalidResponse }; return v
    }
    static func uuid(_ raw: Any?) throws -> UUID {
        let value = try string(raw, max: 36)
        guard let id = UUID(uuidString: value), id.uuidString.lowercased() == value else { throw ScreenFailure.invalidResponse }; return id
    }
    static func number(_ raw: Any?, range: ClosedRange<Double>) throws -> Double {
        guard let v = raw as? NSNumber, CFGetTypeID(v) != CFBooleanGetTypeID(), v.doubleValue.isFinite, range.contains(v.doubleValue) else { throw ScreenFailure.invalidResponse }; return v.doubleValue
    }
    static func integer(_ raw: Any?, range: ClosedRange<Int>) throws -> Int {
        let v = try number(raw, range: Double(range.lowerBound)...Double(range.upperBound))
        guard v.rounded() == v else { throw ScreenFailure.invalidResponse }; return Int(v)
    }
    static func boolean(_ raw: Any?) throws -> Bool {
        guard let v = raw as? NSNumber, CFGetTypeID(v) == CFBooleanGetTypeID() else { throw ScreenFailure.invalidResponse }; return v.boolValue
    }
    static func array(_ raw: Any?, min: Int, max: Int) throws -> [Any] {
        guard let v = raw as? [Any], (min...max).contains(v.count) else { throw ScreenFailure.invalidResponse }; return v
    }
}
