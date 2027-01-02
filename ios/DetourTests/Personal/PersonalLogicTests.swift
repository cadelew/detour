import XCTest
@testable import Detour

final class PersonalLogicTests: XCTestCase {
    func testCategoryFilterIsLocalAndExact() {
        let outdoors = quest(id: "1", category: "outdoors")
        let food = quest(id: "2", category: "food")
        XCTAssertEqual(PersonalLogic.filter([outdoors, food], category: nil).map(\.id), ["1", "2"])
        XCTAssertEqual(PersonalLogic.filter([outdoors, food], category: "food").map(\.id), ["2"])
        XCTAssertTrue(PersonalLogic.filter([outdoors, food], category: "sports").isEmpty)
    }

    func testActiveSessionExpiryUsesWireTimestamp() {
        let session = QuestSession(
            id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            quest: quest(id: "1", category: "outdoors"),
            acceptedAt: "2027-01-15T18:00:00.000Z",
            expiresAt: "2027-01-15T20:00:00.000Z"
        )
        let before = WireDate.parse("2027-01-15T19:59:59.000Z")!
        let after = WireDate.parse("2027-01-15T20:00:00.000Z")!
        XCTAssertFalse(PersonalLogic.isExpired(session, now: before))
        XCTAssertTrue(PersonalLogic.isExpired(session, now: after))
    }

    func testRecapMonthUsesUTCCalendar() {
        let january = Memory(
            id: "m1",
            sessionId: "s1",
            questId: "q1",
            title: "Shapes",
            category: "creative",
            place: "Anywhere",
            completedAt: "2027-01-31T23:20:00.000Z",
            xpAwarded: 50,
            method: "self"
        )
        let february = Memory(
            id: "m2",
            sessionId: "s2",
            questId: "q2",
            title: "Taste test",
            category: "food",
            place: "Anywhere",
            completedAt: "2027-02-01T00:10:00.000Z",
            xpAwarded: 0,
            method: "self"
        )
        let filtered = PersonalLogic.memories(inMonth: "2027-01", from: [january, february], timeZone: .gmt)
        XCTAssertEqual(filtered.map(\.id), ["m1"])
        XCTAssertEqual(PersonalLogic.localMonth(WireDate.parse("2027-02-01T07:30:00.000Z")!, timeZone: TimeZone(identifier: "America/Los_Angeles")!), "2027-01")
    }

    func testFittingPreservesRankAndHonorsFifteenMinutePortableTasks() {
        let profile = Profile(
            handle: "alex",
            interests: ["outdoors", "culture", "creative"],
            origin: "anywhere",
            minutes: 15,
            budgetCents: 1500,
            radiusM: 2000,
            stepFree: false
        )
        let short = quest(id: "short", category: "creative", minutes: 15, totalMinutes: 15, portable: true)
        let long = quest(id: "long", category: "outdoors", minutes: 30, totalMinutes: 30, portable: true)
        let alsoShort = quest(id: "also", category: "food", minutes: 15, totalMinutes: 15, portable: true)

        let fitted = PersonalLogic.fitting([short, long, alsoShort], profile: profile, freeNowMinutes: nil)
        XCTAssertEqual(fitted.map(\.id), ["short", "also"])
        XCTAssertTrue(PersonalLogic.fits(short, profile: profile, freeNowMinutes: nil))
        XCTAssertFalse(PersonalLogic.fits(long, profile: profile, freeNowMinutes: nil))
    }

    func testFittingUsesCalendarWindowWithoutTreatingLaterGapsAsNow() {
        var profile = Profile.defaults
        profile.minutes = 60
        let fifteen = quest(id: "15", category: "creative", minutes: 15, totalMinutes: 15, portable: true)
        let thirty = quest(id: "30", category: "food", minutes: 30, totalMinutes: 30, portable: true)
        let ninety = quest(id: "90", category: "outdoors", minutes: 90, totalMinutes: 90, portable: true)

        XCTAssertEqual(
            PersonalLogic.fitting([fifteen, thirty, ninety], profile: profile, freeNowMinutes: 20).map(\.id),
            ["15"]
        )
        // Busy now still shows what fits your usual time.
        XCTAssertEqual(
            PersonalLogic.fitting([fifteen, thirty], profile: profile, freeNowMinutes: 0).map(\.id),
            PersonalLogic.fitting([fifteen, thirty], profile: profile, freeNowMinutes: nil).map(\.id)
        )
        XCTAssertEqual(
            PersonalLogic.effectiveWindow(profileMinutes: 60, freeNowMinutes: nil),
            60
        )
        XCTAssertEqual(
            PersonalLogic.effectiveWindow(profileMinutes: 30, freeNowMinutes: 90),
            30
        )
    }

    func testFormattingHelpers() {
        XCTAssertEqual(PersonalFormatting.cost(0), "Free")
        XCTAssertEqual(PersonalFormatting.cost(1500), "$15")
        XCTAssertEqual(PersonalFormatting.party(min: 1, max: 1), "Solo")
        XCTAssertEqual(PersonalFormatting.windowCopy(60), "You have 60 minutes.")
        XCTAssertEqual(PersonalFormatting.monthTitle("2027-01"), "January 2027")
        XCTAssertNil(PersonalFormatting.distanceLabel(nil))
        XCTAssertEqual(PersonalFormatting.distanceLabel(0), "0 m")
        XCTAssertEqual(PersonalFormatting.plusXP(40), "+40 XP")

        let portable = quest(id: "p", category: "food", minutes: 15, totalMinutes: 15, portable: true)
        let portableMeta = PersonalFormatting.questMeta(portable)
        XCTAssertEqual(portableMeta, ["15 min", "Free", "Step-free"])
        XCTAssertNil(PersonalFormatting.distanceLabel(portable.distanceM))
    }

    func testFailureClassification() {
        let unavailable = APIError(status: 409, code: "unavailable", message: "Quest is no longer eligible", retryAfter: nil)
        let active = APIError(status: 409, code: "active_session", message: "A session is already open", retryAfter: nil)
        let expired = APIError(status: 410, code: "expired", message: "Session expired", retryAfter: nil)
        XCTAssertTrue(PersonalFailure.isUnavailable(unavailable))
        XCTAssertTrue(PersonalFailure.isActiveSession(active))
        XCTAssertTrue(PersonalFailure.isExpired(expired))
        XCTAssertEqual(PersonalFailure.message(for: unavailable), "Quest is no longer eligible")
    }

    private func quest(
        id: String,
        category: String,
        minutes: Int = 15,
        totalMinutes: Int = 20,
        portable: Bool = false
    ) -> Quest {
        Quest(
            id: id,
            title: "Quest \(id)",
            description: "Do the thing.",
            category: category,
            place: portable ? "Anywhere" : "Campus",
            lat: portable ? nil : 37.8719,
            lng: portable ? nil : -122.2585,
            minutes: minutes,
            totalMinutes: totalMinutes,
            distanceM: portable ? nil : 40,
            costCents: 0,
            minParty: 1,
            maxParty: 1,
            stepFree: true,
            safety: "Stay on public paths.",
            xp: 50,
            reason: "Fits your free window"
        )
    }
}
