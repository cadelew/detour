import XCTest
@testable import Detour

final class TimeGridTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func grid() -> TimeGrid {
        TimeGrid(now: CrewDate.parse("2026-10-05T10:20:00.000Z")!, calendar: calendar)
    }

    func testPastHoursAreClosedAndTheCurrentOneIsClipped() {
        XCTAssertNil(grid().interval(.init(day: 0, row: 0)))
        XCTAssertEqual(grid().interval(.init(day: 0, row: 1))?.start, CrewDate.parse("2026-10-05T10:30:00.000Z"))
    }

    func testNeighbouringHoursJoinAndRoundTrip() {
        let cells: Set<TimeGrid.Cell> = [.init(day: 1, row: 0), .init(day: 1, row: 1), .init(day: 1, row: 3)]
        let ranges = grid().ranges(for: cells)
        XCTAssertEqual(ranges.map(\.start), ["2026-10-06T09:00:00.000Z", "2026-10-06T12:00:00.000Z"])
        XCTAssertEqual(ranges.map(\.end), ["2026-10-06T11:00:00.000Z", "2026-10-06T13:00:00.000Z"])
        XCTAssertEqual(grid().cells(coveredBy: ranges), cells)
    }

    func testDragPaintsAndErasesARectangle() {
        let painted = TimeGrid.paint([], from: .init(day: 2, row: 3), to: .init(day: 1, row: 2), on: true)
        XCTAssertEqual(painted.count, 4)
        let erased = TimeGrid.paint(painted, from: .init(day: 1, row: 2), to: .init(day: 1, row: 3), on: false)
        XCTAssertEqual(erased, [.init(day: 2, row: 2), .init(day: 2, row: 3)])
    }

    func testCalendarEventsBlockTheHoursTheyTouch() {
        let busy = DateInterval(
            start: CrewDate.parse("2026-10-06T09:30:00.000Z")!,
            end: CrewDate.parse("2026-10-06T10:00:00.000Z")!
        )
        let free = grid().cells(freeOf: [busy])
        XCTAssertFalse(free.contains(.init(day: 1, row: 0)))
        XCTAssertTrue(free.contains(.init(day: 1, row: 1)))
    }
}
