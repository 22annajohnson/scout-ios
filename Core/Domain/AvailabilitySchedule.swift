import Foundation

public enum AvailabilityValidation: Error, Equatable, Sendable {
    case overlap, invalidRange, tooManyRanges, invalidTimeZone, invalidDays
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
    public func normalized(rejectOverlaps: Bool = false) throws -> Self {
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
                    if rejectOverlaps && range.startMinute < last.endMinute { throw AvailabilityValidation.overlap }
                    merged[merged.count - 1].endMinute = max(last.endMinute, range.endMinute)
                } else { merged.append(range) }
            }
            guard merged.count <= 8 else { throw AvailabilityValidation.tooManyRanges }
            return AvailabilityDay(day: index + 1, ranges: merged)
        }
        return .init(timeZone: timeZone, days: canonical)
    }
}

public extension AvailabilitySchedule {
    func replacing(_ selected: Set<Int>, with ranges: [AvailabilityRange]) throws -> Self {
        guard !selected.isEmpty, selected.isSubset(of: Set(1...7)) else { throw AvailabilityValidation.invalidDays }
        var result = self
        for i in result.days.indices where selected.contains(result.days[i].day) {
            result.days[i].ranges = ranges
        }
        return try result.normalized(rejectOverlaps: true)
    }

    static func nextFreeRange(in ranges: [AvailabilityRange]) -> AvailabilityRange? {
        guard ranges.count < 8 else { return nil }
        let slots = (0..<96).map { ($0 * 15 + 1080) % 1440 }
        for length in [120, 60, 30, 15] {
            for start in slots where start + length <= 1440 {
                let end = start + length
                if !ranges.contains(where: { start < ($0.endsNextDay ? 1440 : $0.endMinute) && end > $0.startMinute }) {
                    return .init(startMinute: start, endMinute: end)
                }
            }
        }
        return nil
    }
}
