import XCTest
@testable import ScoutDomain

final class AvailabilityScheduleTests: XCTestCase {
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
