import XCTest
@testable import Detour

final class CrewDateTests: XCTestCase {
    func testAlignedQuarterIsInclusive() throws {
        let aligned = try XCTUnwrap(CrewDate.parse("2027-01-15T18:00:00.000Z"))
        XCTAssertTrue(CrewDate.isUTCQuarterHour(aligned))
        XCTAssertEqual(CrewDate.nextQuarterUTC(from: aligned), aligned)
    }

    func testUnalignedTimeRoundsUpToNextUTCQuarter() throws {
        let now = try XCTUnwrap(CrewDate.parse("2027-01-15T18:00:00.001Z"))
        let next = CrewDate.nextQuarterUTC(from: now)
        XCTAssertEqual(CrewDate.format(next), "2027-01-15T18:15:00.000Z")

        let mid = try XCTUnwrap(CrewDate.parse("2027-01-15T18:07:12.000Z"))
        XCTAssertEqual(CrewDate.format(CrewDate.nextQuarterUTC(from: mid)), "2027-01-15T18:15:00.000Z")

        let last = try XCTUnwrap(CrewDate.parse("2027-01-15T18:45:01.000Z"))
        XCTAssertEqual(CrewDate.format(CrewDate.nextQuarterUTC(from: last)), "2027-01-15T19:00:00.000Z")
    }

    func testRoundDownSnapsToQuarter() throws {
        let mid = try XCTUnwrap(CrewDate.parse("2027-01-15T18:29:59.000Z"))
        XCTAssertEqual(CrewDate.format(CrewDate.roundDownToUTCQuarter(mid)), "2027-01-15T18:15:00.000Z")
    }

    func testHorizonIs168Hours() throws {
        let now = try XCTUnwrap(CrewDate.parse("2027-01-15T18:00:00.000Z"))
        let end = CrewDate.horizonEnd(from: now)
        XCTAssertEqual(end.timeIntervalSince(now), 168 * 3600, accuracy: 0.001)
    }

    func testDisplayUsesInjectedDeviceZoneAndLocale() throws {
        let date = try XCTUnwrap(CrewDate.parse("2027-01-16T03:00:00.000Z"))
        let locale = Locale(identifier: "en_US")

        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let tokyoDisplay = CrewDate.displayDateTime(date, timeZone: tokyo, locale: locale)
        XCTAssertTrue(tokyoDisplay.contains("Jan 16"), tokyoDisplay)
        XCTAssertTrue(tokyoDisplay.contains("12:00"), tokyoDisplay)

        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let utcDisplay = CrewDate.displayDateTime(date, timeZone: utc, locale: locale)
        XCTAssertTrue(utcDisplay.contains("Jan 16"), utcDisplay)
        XCTAssertTrue(utcDisplay.contains("3:00"), utcDisplay)

        XCTAssertFalse(tokyoDisplay.contains("Berkeley"))
        XCTAssertFalse(utcDisplay.contains("Pacific"))
    }

    func testDisplayRangeUsesInjectedZoneAcrossMidnight() throws {
        let locale = Locale(identifier: "en_US")
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let range = CrewDate.displayRange(
            start: "2027-01-15T14:00:00.000Z",
            end: "2027-01-15T16:00:00.000Z",
            timeZone: tokyo,
            locale: locale
        )
        XCTAssertTrue(range.contains("Jan 15") || range.contains("January 15"), range)
        XCTAssertTrue(range.contains("11:00"), range)
        XCTAssertTrue(range.contains("1:00"), range)
    }

    func testExpiredInviteAndElapsedPlan() throws {
        let now = try XCTUnwrap(CrewDate.parse("2027-01-15T18:00:00.000Z"))
        XCTAssertTrue(CrewDate.isExpired("2027-01-15T17:59:59.000Z", now: now))
        XCTAssertFalse(CrewDate.isExpired("2027-01-15T18:00:01.000Z", now: now))

        let invite = InviteInfo(id: "cccccccc-cccc-4ccc-8ccc-cccccccccccc", expiresAt: "2027-01-15T17:00:00.000Z")
        XCTAssertTrue(CrewLogic.inviteIsExpired(invite, now: now))
    }

    func testIntervalValidationRejectsOffQuarterAndOutsideHorizon() throws {
        let now = try XCTUnwrap(CrewDate.parse("2027-01-15T18:00:00.000Z"))
        let offQuarter = [
            TimeIntervalDTO(start: "2027-01-15T18:10:00.000Z", end: "2027-01-15T19:00:00.000Z")
        ]
        XCTAssertNotNil(CrewLogic.intervalValidationMessage(offQuarter, now: now))

        let tooSoon = [
            TimeIntervalDTO(start: "2027-01-15T17:45:00.000Z", end: "2027-01-15T18:45:00.000Z")
        ]
        XCTAssertNotNil(CrewLogic.intervalValidationMessage(tooSoon, now: now))

        let valid = [
            TimeIntervalDTO(start: "2027-01-15T18:00:00.000Z", end: "2027-01-15T19:00:00.000Z")
        ]
        XCTAssertNil(CrewLogic.intervalValidationMessage(valid, now: now))

        XCTAssertNotNil(CrewLogic.intervalValidationMessage([], now: now))
    }

    func testPlanStartMustBeFutureQuarterInHorizon() throws {
        let now = try XCTUnwrap(CrewDate.parse("2027-01-15T18:07:00.000Z"))
        let tooSoon = try XCTUnwrap(CrewDate.parse("2027-01-15T18:00:00.000Z"))
        XCTAssertNotNil(CrewLogic.planStartValidationMessage(start: tooSoon, minutes: 60, now: now))

        let ok = try XCTUnwrap(CrewDate.parse("2027-01-15T18:15:00.000Z"))
        XCTAssertNil(CrewLogic.planStartValidationMessage(start: ok, minutes: 60, now: now))
        XCTAssertNotNil(CrewLogic.planStartValidationMessage(start: ok, minutes: 45, now: now))

        let nearHorizon = CrewDate.horizonEnd(from: now).addingTimeInterval(-30 * 60)
        let snappedNearHorizon = CrewDate.roundDownToUTCQuarter(nearHorizon)
        XCTAssertNotNil(CrewLogic.planStartValidationMessage(start: snappedNearHorizon, minutes: 60, now: now))
    }
}
