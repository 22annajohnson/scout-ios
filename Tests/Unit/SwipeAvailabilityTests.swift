import ScoutDomain
import XCTest

final class SwipeAvailabilityTests: XCTestCase {
    private let actor = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    private func deck(edit: (inout [[String: Any]]) -> Void) throws -> SwipeDeck {
        let baseline = try ContractTestSupport.fixture("swipe-deck")
        var days: [[String: Any]] = (1...7).map { day in
            ["day": day, "label": "Day \(day)", "summary": "No shared time",
             "scaleLabels": ["12 AM", "12 PM", "12 AM"], "viewer": [], "player": [], "both": []]
        }
        edit(&days)
        let parameters: [String: Any] = [
            "eyebrow": "Shared time", "title": "Next week", "bestFit": "Your local time", "hint": "Swipe days",
            "viewerLabel": "You", "playerLabel": "Player", "bothLabel": "Both", "selectedDay": 1, "days": days
        ]
        let data = try ContractTestSupport.edit(baseline, nodeID: "profile.availability") { node in
            node = ["item": "AvailabilityOverlap", "id": "profile.availability", "version": 1, "parameters": parameters]
        }
        return try SwipeDeck.decode(data, userID: actor, portable: true)
    }

    func testWeekAcceptsEmptyAndMultipleWindowsInsideSharedStack() throws {
        XCTAssertEqual(try deck { _ in }.candidates.count, 1)
        let candidate = try XCTUnwrap(deck { days in
            days[0]["viewer"] = [["start": 0, "end": 1000]]
            let shared = [["start": 0, "end": 20], ["start": 700, "end": 1000]]
            days[0]["player"] = shared
            days[0]["both"] = shared
        }.candidates.first)
        let node = try XCTUnwrap(candidate.root.children.flatMap(\.children).first { $0.id == "profile.availability" })
        guard case .availability(let week) = node.content else { return XCTFail("Missing weekly panel") }
        XCTAssertEqual(week.days.map(\.id), Array(1...7))
        XCTAssertEqual(week.days[0].both.count, 2)
        XCTAssertTrue(week.days[1].both.isEmpty)
    }

    func testPlayerHoursRemainVisibleWithoutViewerHoursAndBeyondOverlap() throws {
        let candidate = try XCTUnwrap(deck { days in
            days[0]["player"] = [["start": 200, "end": 500]]
            days[1]["viewer"] = [["start": 100, "end": 300]]
            days[1]["player"] = [["start": 200, "end": 500]]
            days[1]["both"] = [["start": 200, "end": 300]]
        }.candidates.first)
        let node = try XCTUnwrap(candidate.root.children.flatMap(\.children).first { $0.id == "profile.availability" })
        guard case .availability(let week) = node.content else { return XCTFail("Missing weekly panel") }
        XCTAssertEqual(week.days[0].player.first?.end, 500)
        XCTAssertTrue(week.days[0].both.isEmpty)
        XCTAssertEqual(week.days[1].player.first?.end, 500)
        XCTAssertEqual(week.days[1].both.first?.end, 300)
    }

    func testRejectsMalformedWeeksAndSharedWindowsOutsideEitherTrack() throws {
        let edits: [(inout [[String: Any]]) -> Void] = [
            { $0.removeLast() }, { $0[0]["day"] = 2 }, { $0[1]["scaleLabels"] = ["12 AM"] },
            { $0[1]["viewer"] = [["start": 30, "end": 25]] },
            { $0[1]["viewer"] = [["start": 0, "end": 1001]] },
            { $0[1]["viewer"] = [["start": 0, "end": 70], ["start": 40, "end": 90]] },
            { $0[0]["player"] = [["start": 0, "end": 100]]; $0[0]["both"] = $0[0]["player"] },
            { $0[0]["viewer"] = [["start": 0, "end": 100]]; $0[0]["both"] = $0[0]["viewer"] },
            { $0[1]["viewer"] = [["start": 0, "end": 40], ["start": 40, "end": 90]] },
            { $0[1]["schedule"] = "private" }
        ]
        for (index, edit) in edits.enumerated() {
            XCTAssertThrowsError(try deck(edit: edit), "Mutation \(index)") {
                XCTAssertEqual($0 as? ScreenFailure, .invalidResponse)
            }
        }
    }
}
