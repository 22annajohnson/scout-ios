import XCTest
@testable import ScoutDomain

final class AvailabilityScheduleTests: XCTestCase {
    func testEditorRejectsOverlapsIncludingSundaySpillAndAllowsTouchingEndpoints() throws {
        var week = AvailabilitySchedule(timeZone: "UTC")
        week.days[0].ranges = [.init(startMinute: 30, endMinute: 90)]
        let overnight = AvailabilityRange(startMinute: 1350, endMinute: 60, endsNextDay: true)
        XCTAssertThrowsError(try week.replacing([7], with: [overnight])) {
            XCTAssertEqual($0 as? AvailabilityValidation, .overlap)
        }
        let first = AvailabilityRange(startMinute: 600, endMinute: 720)
        XCTAssertThrowsError(try week.replacing([3], with: [first, first])) {
            XCTAssertEqual($0 as? AvailabilityValidation, .overlap)
        }
        let adjacent = try week.replacing([3], with: [first, .init(startMinute: 720, endMinute: 780)])
        XCTAssertEqual(adjacent.days[2].ranges, [.init(startMinute: 600, endMinute: 780)])
    }

    func testEditorAppliesOnlySelectedDaysAndSuggestsFreeTime() throws {
        let week = AvailabilitySchedule(timeZone: "UTC")
        let first = try XCTUnwrap(AvailabilitySchedule.nextFreeRange(in: []))
        let second = try XCTUnwrap(AvailabilitySchedule.nextFreeRange(in: [first]))
        XCTAssertGreaterThanOrEqual(second.startMinute, first.endMinute)
        for selected: Set<Int> in [Set(1...7), Set(1...5), [1, 4, 6, 7]] {
            let edited = try week.replacing(selected, with: [first])
            XCTAssertEqual(Set(edited.days.filter { $0.ranges == [first] }.map(\.day)), selected)
        }
        XCTAssertNil(AvailabilitySchedule.nextFreeRange(in: [.init(startMinute: 0, endMinute: 1440)]))
        XCTAssertThrowsError(try week.replacing([], with: [first]))
    }

    func testOvernightWeekWrapMergesOverlappingAndAdjacentWindows() throws {
        var schedule = AvailabilitySchedule(timeZone: "America/New_York")
        schedule.days[6].ranges = [.init(startMinute: 1380, endMinute: 60, endsNextDay: true)]
        schedule.days[0].ranges = [.init(startMinute: 30, endMinute: 90), .init(startMinute: 90, endMinute: 120)]
        let value = try schedule.normalized()
        XCTAssertEqual(value.days[0].ranges, [.init(startMinute: 0, endMinute: 120)])
        XCTAssertEqual(value.days[6].ranges, [.init(startMinute: 1380, endMinute: 1440)])
        XCTAssertEqual(try value.normalized(), value)
    }
    func testGapsRemainSeparateAndSavedEmptyWeekIsValid() throws {
        var schedule = AvailabilitySchedule(timeZone: "UTC")
        XCTAssertEqual(try schedule.normalized().days.flatMap(\.ranges), [])
        schedule.days[1].ranges = [.init(startMinute: 600, endMinute: 660), .init(startMinute: 930, endMinute: 990)]
        XCTAssertEqual(try schedule.normalized(), schedule)
    }
    func testExplicitRangeValidationFailures() throws {
        for range in [AvailabilityRange(startMinute: 600, endMinute: 600),
                      .init(startMinute: 600, endMinute: 540),
                      .init(startMinute: 600, endMinute: 660, endsNextDay: true),
                      .init(startMinute: 600, endMinute: 600, endsNextDay: true),
                      .init(startMinute: 601, endMinute: 660),
                      .init(startMinute: -15, endMinute: 60),
                      .init(startMinute: 1440, endMinute: 0, endsNextDay: true)] {
            var schedule = AvailabilitySchedule(timeZone: "UTC")
            schedule.days[0].ranges = [range]
            XCTAssertThrowsError(try schedule.normalized()) { XCTAssertEqual($0 as? AvailabilityValidation, .invalidRange) }
        }
    }
    func testMidnightSplitCannotExceedNormalizedDayLimit() throws {
        var schedule = AvailabilitySchedule(timeZone: "UTC")
        schedule.days[0].ranges = (0..<8).map { .init(startMinute: 120 + $0 * 60, endMinute: 135 + $0 * 60) }
        schedule.days[6].ranges = [.init(startMinute: 1380, endMinute: 60, endsNextDay: true)]
        XCTAssertThrowsError(try schedule.normalized()) { XCTAssertEqual($0 as? AvailabilityValidation, .tooManyRanges) }
    }
    func testRejectsInvalidZoneAndDuplicateDays() throws {
        XCTAssertThrowsError(try AvailabilitySchedule(timeZone: "not-a-zone").normalized()) {
            XCTAssertEqual($0 as? AvailabilityValidation, .invalidTimeZone)
        }
        var schedule = AvailabilitySchedule(timeZone: "UTC")
        schedule.days[6].day = 1
        XCTAssertThrowsError(try schedule.normalized()) { XCTAssertEqual($0 as? AvailabilityValidation, .invalidDays) }
    }
}
