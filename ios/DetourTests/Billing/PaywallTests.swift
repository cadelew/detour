import XCTest
@testable import Detour

@MainActor
final class PaywallTests: XCTestCase {
    private let userID = "11111111-1111-4111-8111-111111111111"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "PaywallTests")
        defaults.removePersistentDomain(forName: "PaywallTests")
    }

    func testWelcomeDealRunsOneDayAndNeverRestarts() {
        let deal = WelcomeDeal(defaults: defaults)
        XCTAssertNil(deal.end(userID: userID, now: start))

        deal.start(userID: userID, now: start)
        XCTAssertEqual(deal.end(userID: userID, now: start), start.addingTimeInterval(86_400))
        XCTAssertNil(deal.end(userID: userID, now: start.addingTimeInterval(86_400)))

        deal.start(userID: userID, now: start.addingTimeInterval(90_000))
        XCTAssertNil(deal.end(userID: userID, now: start.addingTimeInterval(90_000)))
    }

    func testWelcomeDealIsPerAccountAndIgnoresAClockSetBack() {
        let deal = WelcomeDeal(defaults: defaults)
        deal.start(userID: userID, now: start)
        XCTAssertFalse(deal.hasStarted(userID: "22222222-2222-4222-8222-222222222222"))
        XCTAssertNil(deal.end(userID: userID, now: start.addingTimeInterval(-60)))
    }

    func testCountdownFormat() {
        XCTAssertEqual(WelcomeDeal.countdown(to: start.addingTimeInterval(3_725), from: start), "01:02:05")
        XCTAssertEqual(WelcomeDeal.countdown(to: start, from: start.addingTimeInterval(5)), "00:00:00")
    }

    func testWelcomePlanReplacesTheFullPriceYearOnlyWhileActive() {
        let offers = PaywallOffers.sample
        XCTAssertEqual(offers.plans(welcomeActive: true).map(\.id), ["sample.welcome", "sample.monthly"])
        XCTAssertEqual(offers.plans(welcomeActive: false).map(\.id), ["sample.annual", "sample.monthly"])
    }

    func testNoTrialIsPromisedWithoutOne() {
        let monthly = PaywallOffers.sample.standard[1]
        XCTAssertEqual(monthly.actionTitle, "Subscribe for $4.99 per month")
        XCTAssertFalse(monthly.disclosure.contains("Free"))
    }

    func testReminderFallsTwoDaysBeforeTheCharge() {
        XCTAssertEqual(TrialReminder.fireDate(trialDays: 7, from: start), start.addingTimeInterval(5 * 86_400))
        XCTAssertNil(TrialReminder.fireDate(trialDays: 2, from: start))
    }

    func testPurchaseUnlocksProForTheSignedInUser() async throws {
        let purchasing = MockPurchasing()
        let session = BillingSession(
            configuration: BillingConfiguration(isEnabled: true, publicAPIKey: "test_key"),
            purchasing: purchasing
        )
        session.setUser(userID)
        await session.waitUntilSettled()
        XCTAssertFalse(session.hasPro)

        _ = try await session.purchase(planID: "annual")
        XCTAssertEqual(purchasing.purchaseCalls, ["annual"])
        XCTAssertTrue(session.hasPro)

        session.setUser(nil)
        XCTAssertFalse(session.hasPro)
    }

    func testNothingCanBeBoughtWhenBillingIsDisabled() async {
        let purchasing = MockPurchasing()
        let session = BillingSession(configuration: .disabled, purchasing: purchasing)
        session.setUser(userID)
        do {
            _ = try await session.purchase(planID: "annual")
            XCTFail("expected unavailable")
        } catch {
            XCTAssertEqual(error as? BillingPurchasingError, .unavailable)
        }
        XCTAssertTrue(purchasing.purchaseCalls.isEmpty)
    }

    func testComparisonShowsTheCrewLimits() {
        let rows = Dictionary(uniqueKeysWithValues: PaywallRow.all.map { ($0.title, $0) })
        XCTAssertNil(rows["Friends and crews"])
        XCTAssertEqual(rows["Friends and plans"]?.free, .yes)
        XCTAssertEqual(rows["Crews"]?.spoken, "Crews. Free: 1. Pro: 8.")
        XCTAssertEqual(rows["People per crew"]?.spoken, "People per crew. Free: 6. Pro: 12.")
        XCTAssertEqual(rows["Classic coats"]?.spoken, "Classic coats. Free: included. Pro: included.")
    }

    func testEntitlementMatchesTheDashboard() {
        XCTAssertEqual(PaywallCatalog.entitlementID, "detour_pro")
    }
}
