import Foundation

/// Published windows on a server-labelled local axis for the upcoming week.
public struct SwipeAvailability: Equatable, Sendable {
    public struct Segment: Equatable, Sendable {
        public let start, end: Int
    }
    public struct Day: Equatable, Sendable, Identifiable {
        public let id: Int
        public let label, summary: String
        public let scaleLabels: [String]
        public let viewer, player, both: [Segment]
    }
    public let eyebrow, title, bestFit, hint, viewerLabel, playerLabel, bothLabel: String
    public let selectedDay: Int
    public let days: [Day]

    static func decode(_ p: [String: Any]) throws -> Self {
        try SwipeJSON.keys(p, required: ["eyebrow", "title", "bestFit", "hint", "viewerLabel", "playerLabel", "bothLabel", "selectedDay", "days"])
        func label(_ key: String) throws -> String { try SwipeJSON.string(p[key], max: 240) }
        let days = try SwipeJSON.array(p["days"], min: 7, max: 7).enumerated().map { index, raw -> Day in
            let day = try SwipeJSON.object(raw)
            try SwipeJSON.keys(day, required: ["day", "label", "summary", "scaleLabels", "viewer", "player", "both"])
            let id = try SwipeJSON.integer(day["day"], range: 1...7)
            guard id == index + 1 else { throw ScreenFailure.invalidResponse }
            func segments(_ key: String) throws -> [Segment] {
                var previous = -1
                return try SwipeJSON.array(day[key], min: 0, max: 16).map {
                    let item = try SwipeJSON.object($0)
                    try SwipeJSON.keys(item, required: ["start", "end"])
                    let start = try SwipeJSON.integer(item["start"], range: 0...999)
                    let end = try SwipeJSON.integer(item["end"], range: 1...1000)
                    guard start > previous, end > start else { throw ScreenFailure.invalidResponse }
                    previous = end
                    return Segment(start: start, end: end)
                }
            }
            let labels = try SwipeJSON.array(day["scaleLabels"], min: 3, max: 3).map { try SwipeJSON.string($0, max: 240) }
            let viewer = try segments("viewer"), player = try segments("player"), both = try segments("both")
            for shared in both {
                for track in [viewer, player] {
                    guard track.contains(where: { $0.start <= shared.start && shared.end <= $0.end })
                    else { throw ScreenFailure.invalidResponse }
                }
            }
            return try Day(id: id, label: SwipeJSON.string(day["label"], max: 240),
                           summary: SwipeJSON.string(day["summary"], max: 240), scaleLabels: labels,
                           viewer: viewer, player: player, both: both)
        }
        return try Self(eyebrow: label("eyebrow"), title: label("title"), bestFit: label("bestFit"),
                        hint: label("hint"), viewerLabel: label("viewerLabel"), playerLabel: label("playerLabel"),
                        bothLabel: label("bothLabel"), selectedDay: SwipeJSON.integer(p["selectedDay"], range: 1...7), days: days)
    }
}
