import XCTest
@testable import Detour

final class CalendarGapLogicTests: XCTestCase {
    private let utc = TimeZone(secondsFromGMT: 0)!

    func testOverlappingAndAdjacentSpansMerge() throws {
        let start = try date("2027-01-15T18:00:00.000Z")
        let spans = [
            DateInterval(start: start, duration: 3600),
            DateInterval(start: start.addingTimeInterval(1800), duration: 3600),
            DateInterval(start: start.addingTimeInterval(5400), duration: 1800)
        ]
        let merged = CalendarGapLogic.merge(spans)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].start, start)
        XCTAssertEqual(merged[0].end, start.addingTimeInterval(7200))
    }

    func testSeparatedSpansStaySeparate() throws {
        let start = try date("2027-01-15T18:00:00.000Z")
        let spans = [
            DateInterval(start: start, duration: 1800),
            DateInterval(start: start.addingTimeInterval(3600), duration: 1800)
        ]
        XCTAssertEqual(CalendarGapLogic.merge(spans).count, 2)
    }

    func testCanceledFreeAndDeclinedEventsAreIgnored() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let events = [
            snapshot(start: now, minutes: 60, availability: .busy, status: .canceled),
            snapshot(start: now, minutes: 60, availability: .free, status: .confirmed),
            snapshot(start: now, minutes: 60, availability: .busy, status: .confirmed, declined: true),
            snapshot(start: now.addingTimeInterval(3600), minutes: 30, availability: .busy, status: .confirmed)
        ]
        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 60)
        XCTAssertEqual(result.nextFree?.start, now.addingTimeInterval(90 * 60))
    }

    func testTentativeBusyAllDayAndUnavailableCountAsBusy() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let tentative = snapshot(start: now, minutes: 45, availability: .tentative, status: .tentative)
        XCTAssertEqual(CalendarGapLogic.availability(now: now, events: [tentative]).freeNowMinutes, 0)

        let allDay = CalendarEventSnapshot(
            start: now.addingTimeInterval(-6 * 3600),
            end: now.addingTimeInterval(18 * 3600),
            isAllDay: true,
            availability: .busy,
            status: .confirmed,
            userDeclined: false
        )
        XCTAssertEqual(CalendarGapLogic.availability(now: now, events: [allDay]).freeNowMinutes, 0)

        let unavailable = snapshot(start: now, minutes: 20, availability: .unavailable, status: .confirmed)
        XCTAssertEqual(CalendarGapLogic.availability(now: now, events: [unavailable]).freeNowMinutes, 0)
    }

    func testFreeAllDayDoesNotBlock() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let allDay = CalendarEventSnapshot(
            start: now.addingTimeInterval(-6 * 3600),
            end: now.addingTimeInterval(18 * 3600),
            isAllDay: true,
            availability: .free,
            status: .confirmed,
            userDeclined: false
        )
        let result = CalendarGapLogic.availability(now: now, events: [allDay])
        XCTAssertEqual(result.freeNowMinutes, 24 * 60)
        XCTAssertNil(result.nextFree)
    }

    func testBusyNowReportsZeroAndNextGapOfAtLeastFifteenMinutes() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let events = [
            snapshot(start: now.addingTimeInterval(-10 * 60), minutes: 40, availability: .busy, status: .confirmed),
            snapshot(start: now.addingTimeInterval(40 * 60), minutes: 10, availability: .busy, status: .confirmed),
            snapshot(start: now.addingTimeInterval(70 * 60), minutes: 30, availability: .busy, status: .confirmed)
        ]
        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 0)
        XCTAssertEqual(result.nextFree?.start, now.addingTimeInterval(50 * 60))
        XCTAssertEqual(result.nextFree?.end, now.addingTimeInterval(70 * 60))
    }

    func testCurrentGapUsesWholeMinutesAndKeepsLaterGapSeparate() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let events = [
            snapshot(start: now.addingTimeInterval(90 * 60 + 40), minutes: 30, availability: .busy, status: .confirmed)
        ]
        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 90)
        XCTAssertEqual(result.nextFree?.start, now.addingTimeInterval(120 * 60 + 40))
    }

    func testGapsShorterThanFifteenMinutesAreSkippedForNextFree() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let events = [
            snapshot(start: now, minutes: 30, availability: .busy, status: .confirmed),
            snapshot(start: now.addingTimeInterval(40 * 60), minutes: 20, availability: .busy, status: .confirmed)
        ]
        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 0)
        XCTAssertEqual(result.nextFree?.start, now.addingTimeInterval(60 * 60))
    }

    func testEventsAreClippedToTheNextTwentyFourHours() throws {
        let now = try date("2027-01-15T18:00:00.000Z")
        let events = [
            snapshot(start: now.addingTimeInterval(23 * 3600), minutes: 180, availability: .busy, status: .confirmed)
        ]
        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 23 * 60)
        XCTAssertNil(result.nextFree)
    }

    func testSpringForwardAllDayUsesActualEventBounds() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let dayStart = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 14)))
        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: dayStart))
        XCTAssertEqual(nextDay.timeIntervalSince(dayStart), 23 * 3600, accuracy: 0.5)

        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 10)))
        let allDay = CalendarEventSnapshot(
            start: dayStart,
            end: nextDay,
            isAllDay: true,
            availability: .busy,
            status: .confirmed,
            userDeclined: false
        )
        let result = CalendarGapLogic.availability(now: now, events: [allDay])
        XCTAssertEqual(result.freeNowMinutes, 0)
        XCTAssertEqual(result.nextFree?.start, nextDay)
        XCTAssertEqual(result.nextFree?.end, now.addingTimeInterval(24 * 3600))
        let nextFree = try XCTUnwrap(result.nextFree)
        XCTAssertEqual(
            CalendarGapLogic.wholeMinutes(from: nextFree.start, to: nextFree.end),
            CalendarGapLogic.wholeMinutes(from: nextDay, to: now.addingTimeInterval(24 * 3600))
        )
    }

    func testFallBackAdjacentEventsMergeAcrossRepeatedHour() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let first = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 11, day: 7, hour: 1, minute: 0)))
        let second = first.addingTimeInterval(3600)
        let third = second.addingTimeInterval(3600)
        let now = first.addingTimeInterval(-30 * 60)

        let events = [
            CalendarEventSnapshot(start: first, end: second, isAllDay: false, availability: .busy, status: .confirmed, userDeclined: false),
            CalendarEventSnapshot(start: second, end: third, isAllDay: false, availability: .tentative, status: .tentative, userDeclined: false)
        ]
        let merged = CalendarGapLogic.busySpans(from: events, window: CalendarGapLogic.window(from: now))
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].start, first)
        XCTAssertEqual(merged[0].end, third)

        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 30)
        XCTAssertEqual(result.nextFree?.start, third)
    }

    func testSpringForwardDoesNotInventAMissingHourGap() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let before = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 1, minute: 30)))
        let after = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 3, minute: 0)))
        XCTAssertEqual(after.timeIntervalSince(before), 30 * 60, accuracy: 0.5)

        let now = before.addingTimeInterval(-30 * 60)
        let events = [
            CalendarEventSnapshot(
                start: before,
                end: after,
                isAllDay: false,
                availability: .busy,
                status: .confirmed,
                userDeclined: false
            )
        ]
        let result = CalendarGapLogic.availability(now: now, events: events)
        XCTAssertEqual(result.freeNowMinutes, 30)
        XCTAssertEqual(result.nextFree?.start, after)
    }

    private func snapshot(
        start: Date,
        minutes: Int,
        availability: CalendarEventAvailability,
        status: CalendarEventStatus,
        declined: Bool = false
    ) -> CalendarEventSnapshot {
        CalendarEventSnapshot(
            start: start,
            end: start.addingTimeInterval(TimeInterval(minutes * 60)),
            isAllDay: false,
            availability: availability,
            status: status,
            userDeclined: declined
        )
    }

    private func date(_ value: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = utc
        return try XCTUnwrap(formatter.date(from: value))
    }
}
