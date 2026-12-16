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
        try normalized(rejectOverlaps: rejectOverlaps, additions: [:])
    }

    private func normalized(rejectOverlaps: Bool, additions: [Int: [AvailabilityRange]]) throws -> Self {
        guard timeZone.unicodeScalars.count <= 80,
              TimeZone.knownTimeZoneIdentifiers.contains(timeZone) || timeZone == "UTC" else {
            throw AvailabilityValidation.invalidTimeZone
        }
        guard days.count == 7, Set(days.map(\.day)) == Set(1...7) else { throw AvailabilityValidation.invalidDays }
        var split = Array(repeating: [AvailabilityRange](), count: 7)
        for day in days {
            guard day.ranges.count <= 8 else { throw AvailabilityValidation.tooManyRanges }
            // Limit each input and the merged result. Eight existing windows can still be extended.
            for range in day.ranges + (additions[day.day] ?? []) {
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
    /// Edit the source normally. Copy new or changed windows without deleting other days' hours.
    /// Selecting extra days without editing copies the source schedule as-is.
    func applying(_ ranges: [AvailabilityRange], from source: Int, to selected: Set<Int>) throws -> Self {
        guard !selected.isEmpty, selected.isSubset(of: Set(1...7)),
              let index = days.firstIndex(where: { $0.day == source }) else { throw AvailabilityValidation.invalidDays }
        let original = days[index].ranges
        var result = self
        if selected.contains(source) { result.days[index].ranges = ranges }
        if selected == [source] { return try result.normalized(rejectOverlaps: true) }

        // Reject conflicts inside the editor, but merge collisions with existing destination hours.
        var editor = Self(timeZone: timeZone)
        editor.days[0].ranges = ranges
        _ = try editor.normalized(rejectOverlaps: true)
        let copied = ranges == original ? ranges : ranges.filter { !original.contains($0) }
        let additions = Dictionary(uniqueKeysWithValues: selected.subtracting([source]).map { ($0, copied) })
        return try result.normalized(rejectOverlaps: false, additions: additions)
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
