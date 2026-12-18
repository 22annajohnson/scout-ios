import Foundation

public enum MatchAcknowledgment: String, Sendable, CaseIterable { case banner, inbox, celebration }
public struct MatchBanner: Equatable, Sendable {
    public let category, title, detail, openLabel, dismissLabel: String
}
public struct MatchEvent: Equatable, Sendable, Identifiable {
    public let id, matchID, peerID: UUID
    public let createdAt: Date
    public let unread, bannerPending, celebrationPending, available: Bool
    public let photoID: UUID?
    public let banner: MatchBanner?
    public let latestMessage: ChatMessage?
    public let unreadMessages: Bool
    static func decode(_ raw: Any?, userID: UUID, messaging: Bool = false) throws -> Self {
        let p = try SwipeJSON.object(raw)
        let keys: Set<String> = ["eventId", "matchId", "peerCandidateId", "createdAt", "unread", "bannerPending", "celebrationPending", "photoId", "available", "banner"]
        try SwipeJSON.keys(p, required: messaging ? keys.union(["latestMessage", "unreadMessages"]) : keys)
        let latest = !messaging || p["latestMessage"] is NSNull ? nil : try MessageWire.message(p["latestMessage"])
        let unreadMessages = messaging ? try SwipeJSON.boolean(p["unreadMessages"]) : false
        let peer = try SwipeJSON.uuid(p["peerCandidateId"])
        guard peer != userID else { throw ScreenFailure.invalidResponse }
        let timestamp = try SwipeJSON.string(p["createdAt"], max: 40)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fractional = formatter.date(from: timestamp)
        formatter.formatOptions = [.withInternetDateTime]
        guard let date = fractional ?? formatter.date(from: timestamp) else { throw ScreenFailure.invalidResponse }
        let pending = try SwipeJSON.boolean(p["bannerPending"])
        let celebration = try SwipeJSON.boolean(p["celebrationPending"])
        let available = try SwipeJSON.boolean(p["available"])
        guard !unreadMessages || latest != nil, available || latest == nil else { throw ScreenFailure.invalidResponse }
        let photo = p["photoId"] is NSNull ? nil : try SwipeJSON.uuid(p["photoId"])
        let banner: MatchBanner?
        if p["banner"] is NSNull { banner = nil }
        else {
            let b = try SwipeJSON.object(p["banner"])
            try SwipeJSON.keys(b, required: ["category", "title", "detail", "openLabel", "dismissLabel"])
            banner = try .init(category: SwipeJSON.string(b["category"], max: 80), title: SwipeJSON.string(b["title"], max: 240), detail: SwipeJSON.string(b["detail"], max: 240), openLabel: SwipeJSON.string(b["openLabel"], max: 240), dismissLabel: SwipeJSON.string(b["dismissLabel"], max: 240))
        }
        guard !(pending && celebration), pending == (banner != nil), available || (photo == nil && !celebration) else { throw ScreenFailure.invalidResponse }
        return try .init(id: SwipeJSON.uuid(p["eventId"]), matchID: SwipeJSON.uuid(p["matchId"]), peerID: peer, createdAt: date, unread: SwipeJSON.boolean(p["unread"]), bannerPending: pending, celebrationPending: celebration, available: available, photoID: photo, banner: banner, latestMessage: latest, unreadMessages: unreadMessages)
    }
    public static func decodeDetail(_ data: Data, userID: UUID, matchID: UUID) throws -> Self {
        let p = try SwipeJSON.envelope(data, payload: "result")
        try SwipeJSON.keys(p, required: ["userId", "event"])
        guard try SwipeJSON.uuid(p["userId"]) == userID else { throw ScreenFailure.unauthorized }
        let event = try decode(p["event"], userID: userID)
        guard event.matchID == matchID else { throw ScreenFailure.invalidResponse }
        return event
    }
    public static func validateAcknowledgment(_ data: Data, userID: UUID, eventID: UUID, kind: MatchAcknowledgment) throws {
        let p = try SwipeJSON.envelope(data, payload: "result")
        try SwipeJSON.keys(p, required: ["userId", "eventId", "kind"])
        guard try SwipeJSON.uuid(p["userId"]) == userID else { throw ScreenFailure.unauthorized }
        guard try SwipeJSON.uuid(p["eventId"]) == eventID, p["kind"] as? String == kind.rawValue else { throw ScreenFailure.invalidResponse }
    }
}
public enum MatchMessage: String, CaseIterable, Sendable {
    case loading, loadFailed, retry, loadMore, emptyTitle, emptyDetail, unavailableProfile
    public var fallback: String {
        switch self {
        case .loading: "Loading your matches…"
        case .loadFailed: "Your matches are unavailable. Try again."
        case .retry: "Retry"
        case .loadMore: "Load more"
        case .emptyTitle: "No matches yet"
        case .emptyDetail: "Your matches will appear here."
        case .unavailableProfile: "Profile unavailable"
        }
    }
}
public struct MatchInboxNode: Equatable, Sendable, Identifiable {
    public enum Content: Equatable, Sendable {
        case portable(PortableComponent)
        case screen, stack(Int), text(String, role: String), header(title: String, unreadLabel: String)
        case row(eventID: UUID, name: String, preview: String, context: String, time: String, accessibilityLabel: String)
    }
    public let id: String
    public let content: Content
    public let presentation: ComponentPresentation
    public let children: [MatchInboxNode]
}
public struct InboxOverviewCopy: Sendable {
    public let styles: [InboxPart: InboxPresentation]
    public let dismissLabel: String?
    public let all, newMatches, startChat, conversations, updates, emptyNew: String

    init(_ raw: Any) throws {
        let values = try SwipeJSON.object(raw)
        try SwipeJSON.keys(values, required: ["all", "newMatches", "startChat", "conversations", "updates", "emptyNew"],
                           optional: ["styles", "dismissLabel"])
        dismissLabel = try values["dismissLabel"].map { try SwipeJSON.string($0, max: 120) }
        let rawStyles = try values["styles"].map(SwipeJSON.object) ?? [:]
        styles = try Dictionary(uniqueKeysWithValues: rawStyles.map { key, value in
            guard let part = InboxPart(rawValue: key) else { throw ScreenFailure.unsupported }
            return (part, try InboxPresentation(value, part: part))
        })
        func label(_ key: String) throws -> String { try SwipeJSON.string(values[key], max: 120) }
        all = try label("all")
        newMatches = try label("newMatches")
        startChat = try label("startChat")
        conversations = try label("conversations")
        updates = try label("updates")
        emptyNew = try label("emptyNew")
    }
}

public struct MatchInboxPage: Sendable {
    public struct Invite: Identifiable, Sendable {
        public let gameID, matchID: UUID
        public var id: String { "\(matchID)/\(gameID)" }
        public let start: Date
    }
    public internal(set) var invites: [Invite] = []
    public let overview: InboxOverviewCopy?
    public let userID: UUID
    public let events, notifications: [MatchEvent]
    public let nextCursor: UUID?
    public let root: MatchInboxNode
    public let messages: [MatchMessage: String]
    public static func decode(_ data: Data, userID: UUID, portable: Bool = false, messaging: Bool = false) throws -> Self {
        let p = try SwipeJSON.envelope(data, payload: "result")
        try SwipeJSON.keys(p, required: ["userId", "events", "notifications", "nextCursor", "screen", "messages"], optional: messaging ? ["overview", "invites"] : [])
        guard try SwipeJSON.uuid(p["userId"]) == userID else { throw ScreenFailure.unauthorized }
        let events = try SwipeJSON.array(p["events"], min: 0, max: 20).map { try MatchEvent.decode($0, userID: userID, messaging: messaging) }
        let notifications = try SwipeJSON.array(p["notifications"], min: 0, max: 5).map { try MatchEvent.decode($0, userID: userID, messaging: messaging) }
        for list in [events, notifications] {
            guard Set(list.map(\.id)).count == list.count, Set(list.map(\.matchID)).count == list.count else { throw ScreenFailure.invalidResponse }
        }
        guard notifications.allSatisfy({ $0.bannerPending && $0.banner != nil }) else { throw ScreenFailure.invalidResponse }
        for notification in notifications {
            if let event = events.first(where: { $0.id == notification.id }), event != notification { throw ScreenFailure.invalidResponse }
        }
        let rawMessages = try SwipeJSON.object(p["messages"])
        try SwipeJSON.keys(rawMessages, required: Set(MatchMessage.allCases.map(\.rawValue)))
        var messages: [MatchMessage: String] = [:]
        for key in MatchMessage.allCases { messages[key] = try SwipeJSON.string(rawMessages[key.rawValue], max: 240) }
        var parser = InboxParser(portable: portable, events: Set(events.map(\.id)))
        let root = try parser.node(SwipeJSON.document(p["screen"]), parent: nil, depth: 1)
        let cursor = p["nextCursor"] is NSNull ? nil : try SwipeJSON.uuid(p["nextCursor"])
        guard cursor == nil || (events.count == 20 && events.last?.id == cursor) else { throw ScreenFailure.invalidResponse }
        var result = try Self(overview: p["overview"].map(InboxOverviewCopy.init), userID: userID, events: events, notifications: notifications, nextCursor: cursor, root: root, messages: messages)
        let dateParser = ISO8601DateFormatter()
        result.invites = try SwipeJSON.array(p["invites"] ?? [], min: 0, max: 30).map {
            let row = try SwipeJSON.object($0)
            try SwipeJSON.keys(row, required: ["gameId", "matchId", "startsAt"])
            let match = try SwipeJSON.uuid(row["matchId"])
            guard (events + notifications).contains(where: { $0.matchID == match && $0.available }),
                  let start = dateParser.date(from: try SwipeJSON.string(row["startsAt"], max: 20))
            else { throw ScreenFailure.invalidResponse }
            return Invite(gameID: try SwipeJSON.uuid(row["gameId"]), matchID: match, start: start)
        }
        guard Set(result.invites.map(\.id)).count == result.invites.count else { throw ScreenFailure.invalidResponse }
        return result
    }
}
private struct InboxParser {
    var portable = false
    let events: Set<UUID>
    var ids: Set<String> = []
    var rows: Set<UUID> = []
    var header = false
    mutating func node(_ raw: Any, parent: String?, depth: Int) throws -> MatchInboxNode {
        guard depth <= 6, ids.count < 100 else { throw ScreenFailure.invalidResponse }
        let value = try SwipeJSON.object(raw)
        let item = try SwipeJSON.string(value["item"], max: 80)
        if portable, PresentationRegistry.accepts(item, parent: parent) {
            let shared = try PresentationRegistry.decode(value)
            guard ids.insert(shared.id).inserted else { throw ScreenFailure.invalidResponse }
            var children: [MatchInboxNode] = []
            for child in shared.children { children.append(try node(child, parent: "Stack", depth: depth + 1)) }
            return .init(id: shared.id, content: .portable(shared.component), presentation: shared.style, children: children)
        }
        let allowed: Set<String> = parent == nil ? ["MatchInbox"] : parent == "MatchInbox" ? ["MatchInboxHeader", "MatchRow", "Stack", "Text"] : parent == "Stack" ? ["MatchRow", "Stack", "Text"] : []
        guard allowed.contains(item) else { throw ScreenFailure.unsupported }
        let container = item == "MatchInbox" || item == "Stack"
        try SwipeJSON.keys(value, required: container ? ["item", "id", "version", "parameters", "components"] : ["item", "id", "version", "parameters"], optional: ["presentation"])
        let id = try SwipeJSON.identifier(value["id"])
        guard ids.insert(id).inserted else { throw ScreenFailure.invalidResponse }
        _ = try SwipeJSON.integer(value["version"], range: 1...1)
        let p = try SwipeJSON.object(value["parameters"])
        let content: MatchInboxNode.Content
        var alias = "AuthIntroduction"
        switch item {
        case "MatchInbox":
            try SwipeJSON.keys(p, required: ["requiredNativeState"])
            guard p["requiredNativeState"] as? String == "sessionVerified" else { throw ScreenFailure.invalidResponse }
            content = .screen; alias = "AuthScreen"
        case "Stack":
            try SwipeJSON.keys(p, required: ["spacing"])
            guard let name = p["spacing"] as? String, let spacing = ["compact": 8, "regular": 16, "spacious": 24][name] else { throw ScreenFailure.unsupported }
            content = .stack(spacing); alias = "AuthStack"
        case "Text":
            try SwipeJSON.keys(p, required: ["text", "role"])
            let role = try SwipeJSON.string(p["role"], max: 80)
            guard ["headline", "body", "label", "caption"].contains(role) else { throw ScreenFailure.unsupported }
            content = try .text(SwipeJSON.string(p["text"], max: 500), role: role)
        case "MatchInboxHeader":
            guard !header else { throw ScreenFailure.invalidResponse }; header = true
            try SwipeJSON.keys(p, required: ["title", "unreadLabel"])
            content = try .header(title: SwipeJSON.string(p["title"], max: 80), unreadLabel: SwipeJSON.string(p["unreadLabel"], max: 80))
        case "MatchRow":
            try SwipeJSON.keys(p, required: ["eventId", "name", "preview", "context", "timeLabel", "accessibilityLabel", "action"])
            let event = try SwipeJSON.uuid(p["eventId"])
            guard events.contains(event), rows.insert(event).inserted else { throw ScreenFailure.invalidResponse }
            let action = try SwipeJSON.object(p["action"])
            try SwipeJSON.keys(action, required: ["kind", "operation", "eventId"])
            guard action["kind"] as? String == "native", action["operation"] as? String == "matches.open", try SwipeJSON.uuid(action["eventId"]) == event else { throw ScreenFailure.unsupported }
            content = try .row(eventID: event, name: SwipeJSON.string(p["name"], max: 80), preview: SwipeJSON.string(p["preview"], max: 240), context: SwipeJSON.string(p["context"], max: 80), time: SwipeJSON.string(p["timeLabel"], max: 80), accessibilityLabel: SwipeJSON.string(p["accessibilityLabel"], max: 240)); alias = "ProfileDetails"
        default: throw ScreenFailure.unsupported
        }
        let style = try ComponentPresentation.decode(value["presentation"], component: alias, onboarding: item == "Stack")
        var children: [MatchInboxNode] = []
        if container {
            for child in try SwipeJSON.array(value["components"], min: 1, max: item == "MatchInbox" ? 16 : 12) { children.append(try node(child, parent: item, depth: depth + 1)) }
        }
        return .init(id: id, content: content, presentation: style, children: children)
    }
}
public protocol MatchInboxProviding: Sendable {
    func matches(userID: UUID, cursor: UUID?, focus: UUID?) async throws -> MatchInboxPage
    func match(_ matchID: UUID, userID: UUID) async throws -> MatchEvent
    func acknowledge(_ eventID: UUID, kind: MatchAcknowledgment, userID: UUID) async throws
    func matchPhoto(_ photoID: UUID, matchID: UUID, userID: UUID) async throws -> Data
}

public struct MatchInboxServiceError: Error, Equatable, Sendable {
    public let code, message: String
    public let retryable: Bool
    public static func decode(_ data: Data) throws -> Self {
        let p = try SwipeJSON.envelope(data, payload: "error")
        try SwipeJSON.keys(p, required: ["code", "message", "retryable"])
        let code = try SwipeJSON.string(p["code"], max: 80)
        guard ["invalid_input", "unsupported_capability", "match_not_found", "photo_not_found", "storage_unavailable", "unauthenticated", "forbidden", "provider_unavailable"].contains(code) else { throw ScreenFailure.unsupported }
        return try .init(code: code, message: SwipeJSON.string(p["message"], max: 240), retryable: SwipeJSON.boolean(p["retryable"]))
    }
}
