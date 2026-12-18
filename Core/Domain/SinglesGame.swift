import Foundation

public enum GameAction: String, Sendable { case accept, decline, cancel, reschedule }
public enum GameCommand: Equatable, Sendable {
    case list
    case check(Date, Int, replacing: UUID? = nil)
    case propose(UUID, Date, Int, String, replacing: UUID? = nil)
    case respond(UUID, GameAction)
}
public enum GameFailure: Error { case busy, closed, invalidInput, unavailable }
public protocol GameProviding: Sendable {
    func schedule(userID: UUID, matchID: UUID, command: GameCommand) async throws -> GamePage
}

public struct SinglesGame: Identifiable, Sendable {
    public enum Status: String, Sendable { case pending, confirmed, declined, cancelled, rescheduled }
    public let id: UUID
    public let replacesGameID: UUID?
    public let start: Date
    public let minutes: Int
    public let court: String
    public let fromMe: Bool
    public let status: Status
    public let actions: [GameAction]
    public let remindAt: Date?
    public let createdAt, respondedAt: Date?

    init(_ raw: Any) throws {
        let row = try SwipeJSON.object(raw)
        try SwipeJSON.keys(row, required: ["gameId", "replacesGameId", "startsAt", "durationMinutes", "court", "fromMe", "status", "actions", "remindAt"], optional: ["createdAt", "respondedAt"])
        func timestamp(_ value: Any) throws -> Date {
            let text = try SwipeJSON.string(value, max: 36)
            let formatter = ISO8601DateFormatter()
            if text.contains(".") { formatter.formatOptions.insert(.withFractionalSeconds) }
            guard let date = formatter.date(from: text) else { throw ScreenFailure.invalidResponse }
            return date
        }
        createdAt = try row["createdAt"].map(timestamp)
        respondedAt = try row["respondedAt"].map(timestamp)
        id = try SwipeJSON.uuid(row["gameId"])
        replacesGameID = row["replacesGameId"] is NSNull ? nil : try SwipeJSON.uuid(row["replacesGameId"])
        guard replacesGameID != id else { throw ScreenFailure.invalidResponse }
        func time(_ raw: Any?) throws -> Date {
            let text = try SwipeJSON.string(raw, max: 20)
            guard let date = ISO8601DateFormatter().date(from: text), text.hasSuffix(":00Z"),
                  date.ISO8601Format() == text else { throw ScreenFailure.invalidResponse }
            return date
        }
        start = try time(row["startsAt"])
        minutes = try SwipeJSON.integer(row["durationMinutes"], range: 30...180)
        court = try SwipeJSON.string(row["court"], max: 120)
        fromMe = try SwipeJSON.boolean(row["fromMe"])
        guard let value = Status(rawValue: try SwipeJSON.string(row["status"], max: 16)) else { throw ScreenFailure.invalidResponse }
        status = value
        actions = try SwipeJSON.array(row["actions"], min: 0, max: 2).map {
            guard let action = GameAction(rawValue: try SwipeJSON.string($0, max: 10)) else { throw ScreenFailure.invalidResponse }
            return action
        }
        remindAt = row["remindAt"] is NSNull ? nil : try time(row["remindAt"])
        let allowed: Set<GameAction> = switch status {
        case .pending where !fromMe: [.accept, .decline]
        case .confirmed: [.reschedule, .cancel]
        default: []
        }
        guard Set(actions).count == actions.count, allowed.isSuperset(of: actions),
              remindAt == nil || (status == .confirmed && remindAt == start.addingTimeInterval(-3600))
        else { throw ScreenFailure.invalidResponse }
    }
}

public struct GamePage: Sendable {
    public enum Label: String, CaseIterable, Sendable {
        case propose, accept, decline, pending, confirmed, declined, reminder, busy, tools, date, time, duration
        case reschedule, cancelGame, cancelled, rescheduled, replacementPending
        case court, cancel, retry, sheetTitle, closeLabel, loadFailed, saveFailed, unavailable, invalidInput, closed
    }
    public let games: [SinglesGame]
    public let free: Bool?
    public let busy: Set<Date>
    private let copy: [Label: String]
    public subscript(_ key: Label) -> String { copy[key] ?? "" }

    public init(data: Data, userID: UUID, matchID: UUID) throws {
        let page = try SwipeJSON.envelope(data, payload: "result", maximumBytes: 65536)
        try SwipeJSON.keys(page, required: ["userId", "matchId", "games", "free", "copy"], optional: ["busy"])
        let parser = ISO8601DateFormatter()
        busy = try Set(SwipeJSON.array(page["busy"] ?? [], min: 0, max: 201).map {
            guard let date = parser.date(from: try SwipeJSON.string($0, max: 20)) else { throw ScreenFailure.invalidResponse }
            return date
        })
        guard try SwipeJSON.uuid(page["userId"]) == userID else { throw ScreenFailure.unauthorized }
        guard try SwipeJSON.uuid(page["matchId"]) == matchID else { throw ScreenFailure.invalidResponse }
        free = page["free"] is NSNull ? nil : try SwipeJSON.boolean(page["free"])
        games = try SwipeJSON.array(page["games"], min: 0, max: 30).map(SinglesGame.init)
        guard Set(games.map(\.id)).count == games.count else { throw ScreenFailure.invalidResponse }
        let labels = try SwipeJSON.object(page["copy"])
        try SwipeJSON.keys(labels, required: Set(Label.allCases.map(\.rawValue)))
        copy = try Dictionary(uniqueKeysWithValues: Label.allCases.map { ($0, try SwipeJSON.string(labels[$0.rawValue], max: 240)) })
    }
}
