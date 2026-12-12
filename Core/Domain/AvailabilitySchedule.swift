import Foundation

public enum AvailabilityValidation: Error, Equatable, Sendable {
    case invalidRange, tooManyRanges, invalidTimeZone, invalidDays
}

public struct AvailabilityRange: Codable, Equatable, Sendable {
    public var startMinute, endMinute: Int
    public var endsNextDay: Bool
    public init(startMinute: Int, endMinute: Int, endsNextDay: Bool = false) {
        self.startMinute = startMinute; self.endMinute = endMinute; self.endsNextDay = endsNextDay
    }
}
public struct AvailabilityDay: Codable, Equatable, Sendable {
    public var day: Int
    public var ranges: [AvailabilityRange]
    public init(day: Int, ranges: [AvailabilityRange] = []) { self.day = day; self.ranges = ranges }
}
public struct AvailabilitySchedule: Codable, Equatable, Sendable {
    public var timeZone: String
    public var days: [AvailabilityDay]
    public init(timeZone: String, days: [AvailabilityDay] = (1...7).map { AvailabilityDay(day: $0) }) {
        self.timeZone = timeZone; self.days = days
    }
    /// Local draft normalization mirrors the agreed save boundary. The server remains authoritative.
    public func normalized() throws -> Self {
        guard timeZone.unicodeScalars.count <= 80,
              TimeZone.knownTimeZoneIdentifiers.contains(timeZone) || timeZone == "UTC" else {
            throw AvailabilityValidation.invalidTimeZone
        }
        guard days.count == 7, Set(days.map(\.day)) == Set(1...7) else { throw AvailabilityValidation.invalidDays }
        var split = Array(repeating: [AvailabilityRange](), count: 7)
        for day in days {
            guard day.ranges.count <= 8 else { throw AvailabilityValidation.tooManyRanges }
            for range in day.ranges {
                guard (0...1425).contains(range.startMinute), (0...1440).contains(range.endMinute),
                      range.startMinute % 15 == 0, range.endMinute % 15 == 0 else { throw AvailabilityValidation.invalidRange }
                if range.endsNextDay {
                    guard range.endMinute < range.startMinute else { throw AvailabilityValidation.invalidRange }
                    split[day.day - 1].append(.init(startMinute: range.startMinute, endMinute: 1440))
                    if range.endMinute > 0 { split[day.day % 7].append(.init(startMinute: 0, endMinute: range.endMinute)) }
                } else {
                    guard range.endMinute > range.startMinute else { throw AvailabilityValidation.invalidRange }
                    split[day.day - 1].append(range)
                }
            }
        }
        let canonical = try split.enumerated().map { index, ranges -> AvailabilityDay in
            var merged: [AvailabilityRange] = []
            for range in ranges.sorted(by: { $0.startMinute < $1.startMinute }) {
                if let last = merged.last, range.startMinute <= last.endMinute {
                    merged[merged.count - 1].endMinute = max(last.endMinute, range.endMinute)
                } else { merged.append(range) }
            }
            guard merged.count <= 8 else { throw AvailabilityValidation.tooManyRanges }
            return AvailabilityDay(day: index + 1, ranges: merged)
        }
        return .init(timeZone: timeZone, days: canonical)
    }
}
