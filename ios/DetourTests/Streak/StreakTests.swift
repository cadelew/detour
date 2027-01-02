import XCTest
@testable import Detour

final class StreakTests: XCTestCase {
    func testDecodesStatusWithNullMilestone() throws {
        let json = Data("""
        {"current":400,"longest":400,"doneToday":true,"today":"2027-01-15","freezes":2,"maxFreezes":2,"freezePrice":50,
         "days":[{"day":"2027-01-14","kind":"freeze"},{"day":"2027-01-15","kind":"quest"}],"nextMilestone":null}
        """.utf8)
        let status = try JSONDecoder().decode(StreakStatus.self, from: json)
        XCTAssertNil(status.nextMilestone)
        XCTAssertEqual(status.days.map(\.kind), [.freeze, .quest])
        XCTAssertEqual(status.freezePrice, 50)
    }

    func testDecodesGain() throws {
        let json = Data(#"{"current":7,"extended":true,"milestoneCoins":50,"freezeEarned":true}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(StreakGain.self, from: json),
                       StreakGain(current: 7, extended: true, milestoneCoins: 50, freezeEarned: true))
    }

    func testWeekCrossesLeapDayAndNewYear() {
        XCTAssertEqual(StreakLogic.week(endingOn: "2028-03-02"),
                       ["2028-02-25", "2028-02-26", "2028-02-27", "2028-02-28", "2028-02-29", "2028-03-01", "2028-03-02"])
        XCTAssertEqual(StreakLogic.week(endingOn: "2027-01-03").first, "2026-12-28")
    }

    func testMonthGrid() {
        // February 2028 starts on a Tuesday.
        let sunday = StreakLogic.monthGrid(of: "2028-02-10", offset: 0, firstWeekday: 1)
        XCTAssertEqual(sunday.prefix(3), [nil, nil, "2028-02-01"])
        XCTAssertEqual(sunday.last, "2028-02-29")
        let monday = StreakLogic.monthGrid(of: "2028-02-10", offset: 0, firstWeekday: 2)
        XCTAssertEqual(monday.prefix(2), [nil, "2028-02-01"])
        XCTAssertEqual(StreakLogic.monthGrid(of: "2027-01-15", offset: -1, firstWeekday: 1).last, "2026-12-31")
    }

    func testBackStopsAtLoadedDays() {
        // 119 days before 2027-01-15 is 2026-09-18.
        XCTAssertTrue(StreakLogic.canGoBack(from: "2027-01-15", offset: -3))
        XCTAssertFalse(StreakLogic.canGoBack(from: "2027-01-15", offset: -4))
    }

    func testMilestoneProgress() {
        XCTAssertEqual(StreakLogic.progress(current: 0), 0)
        XCTAssertEqual(StreakLogic.progress(current: 6), 6.0 / 7)
        XCTAssertEqual(StreakLogic.progress(current: 7), 0.5)
        XCTAssertEqual(StreakLogic.progress(current: 365), 1)
        XCTAssertEqual(StreakLogic.nextMilestone(after: 7), .init(days: 14, coins: 80))
        XCTAssertNil(StreakLogic.nextMilestone(after: 365))
    }

    private var utc: Calendar { StreakLogic.calendar }

    private func at(_ day: String, _ hour: Int) -> Date {
        StreakLogic.date(day)!.addingTimeInterval(Double(hour) * 3600)
    }

    private func reminders(now: Date, done: Bool) -> [Date] {
        StreakReminder.dates(now: now, hour: 17, minute: 0, doneToday: done, calendar: utc)
    }

    func testRemindersStopAfterSevenDays() {
        let dates = reminders(now: at("2027-01-15", 9), done: false)
        XCTAssertEqual(dates.count, 7)
        XCTAssertEqual(dates.first, at("2027-01-15", 17))
        XCTAssertEqual(dates.last, at("2027-01-21", 17))
    }

    func testRemindersSkipADoneToday() {
        let dates = reminders(now: at("2027-01-15", 9), done: true)
        XCTAssertEqual(dates.count, 6)
        XCTAssertEqual(dates.first, at("2027-01-16", 17))
    }

    func testRemindersSkipAPassedTime() {
        let dates = reminders(now: at("2027-01-15", 18), done: false)
        XCTAssertEqual(dates.count, 6)
        XCTAssertEqual(dates.first, at("2027-01-16", 17))
        XCTAssertEqual(dates.last, at("2027-01-21", 17))
    }
}
