import Foundation

/// The path binds the match. Verify both identities again before exposing any private text.
public enum MessageWire {
    public static let capability = "messages-v1"
    public static let sequenceLimit = 9_007_199_254_740_991
    public static let textLimit = 2000

    public static func validText(_ text: String) -> Bool {
        text.unicodeScalars.count <= textLimit &&
            !text.utf8.contains(0) &&
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func result(_ data: Data, userID: UUID, matchID: UUID, fields: Set<String>) throws -> [String: Any] {
        let payload = try SwipeJSON.envelope(data, payload: "result")
        try SwipeJSON.keys(payload, required: fields.union(["userId", "matchId"]))
        guard try SwipeJSON.uuid(payload["userId"]) == userID else { throw ScreenFailure.unauthorized }
        guard try SwipeJSON.uuid(payload["matchId"]) == matchID else { throw ScreenFailure.invalidResponse }
        return payload
    }

    static func message(_ value: Any?) throws -> ChatMessage {
        let body = try SwipeJSON.object(value)
        try SwipeJSON.keys(body, required: ["clientMessageId", "sequence", "fromMe", "text", "sentAt"])
        let text = try SwipeJSON.string(body["text"], max: textLimit)
        let timestamp = try SwipeJSON.string(body["sentAt"], max: 40)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fractional = iso.date(from: timestamp)
        iso.formatOptions = [.withInternetDateTime]
        guard let date = fractional ?? iso.date(from: timestamp), timestamp.hasSuffix("Z"),
              validText(text) else { throw ScreenFailure.invalidResponse }
        return try ChatMessage(clientMessageID: SwipeJSON.uuid(body["clientMessageId"]),
            sequence: SwipeJSON.integer(body["sequence"], range: 1...sequenceLimit),
            fromMe: SwipeJSON.boolean(body["fromMe"]), text: text, sentAt: date)
    }

    public static func page(_ data: Data, userID: UUID, matchID: UUID, before: Int?) throws -> ChatPage {
        let body = try result(data, userID: userID, matchID: matchID, fields: ["messages", "nextBefore", "readThrough", "header", "emptyState", "copy"])
        let messages = try SwipeJSON.array(body["messages"], min: 0, max: 30).map(message)
        let cursor = body["nextBefore"] is NSNull ? nil : try SwipeJSON.integer(body["nextBefore"], range: 1...sequenceLimit)
        guard zip(messages, messages.dropFirst()).allSatisfy({ $0.sequence < $1.sequence }),
              messages.allSatisfy({ $0.sequence < (before ?? Int.max) }),
              cursor == nil || cursor == messages.first?.sequence else { throw ScreenFailure.invalidResponse }
        return try ChatPage(messages: messages, nextBefore: cursor,
            readThrough: SwipeJSON.integer(body["readThrough"], range: 0...sequenceLimit),
            presentation: ConversationPresentation.decode(header: body["header"], emptyState: body["emptyState"], copy: body["copy"]))
    }

    public static func receipt(_ data: Data, userID: UUID, matchID: UUID, key: UUID, text: String) throws -> ChatMessage {
        let body = try result(data, userID: userID, matchID: matchID, fields: ["message"])
        let item = try message(body["message"])
        guard item.fromMe, item.clientMessageID == key, item.text == text else { throw ScreenFailure.invalidResponse }
        return item
    }

    public static func position(_ data: Data, userID: UUID, matchID: UUID, through: Int) throws -> Int {
        guard (1...sequenceLimit).contains(through) else { throw ScreenFailure.invalidResponse }
        let body = try result(data, userID: userID, matchID: matchID, fields: ["readThrough"])
        return try SwipeJSON.integer(body["readThrough"], range: through...sequenceLimit)
    }
}
