import XCTest
@testable import Detour

@MainActor
final class BillingSessionTests: XCTestCase {
    private let alex = "11111111-1111-4111-8111-111111111111"
    private let sam = "22222222-2222-4222-8222-222222222222"
    private let publicKey = "appl_public_test_key_not_real"

    func testDefaultConfigurationIsDisabledWithoutSecrets() {
        let loaded = BillingConfiguration.load(environment: [:], infoDictionary: [:])
        XCTAssertEqual(loaded, .disabled)
        XCTAssertFalse(loaded.isActive)
        XCTAssertNil(loaded.publicAPIKey)
    }

    func testSecretKeysNeverActivateBilling() {
        let loaded = BillingConfiguration.load(
            environment: [
                "DETOUR_REVENUECAT_ENABLED": "1",
                "REVENUECAT_PUBLIC_API_KEY": "sk_secret_must_not_ship"
            ],
            infoDictionary: [:]
        )
        XCTAssertTrue(loaded.isEnabled)
        XCTAssertFalse(loaded.isActive)
        XCTAssertFalse(BillingConfiguration.isPublicSDKKey("dk_developer_key"))
        XCTAssertTrue(BillingConfiguration.isPublicSDKKey("appl_public_test_key_not_real"))
        XCTAssertTrue(BillingConfiguration.isPublicSDKKey("test_public_store_key_not_real"))
    }

    func testDisabledSessionIgnoresAuthenticatedUserAndMakesNoCalls() async {
        let purchasing = MockPurchasing()
        let session = BillingSession(configuration: .disabled, purchasing: purchasing)
        session.setUser(alex)
        await session.waitUntilSettled()
        XCTAssertEqual(session.status.state, .disabled)
        XCTAssertEqual(session.currentUserID, alex)
        XCTAssertTrue(purchasing.identifyCalls.isEmpty)
        let restored = await session.restorePurchases()
        XCTAssertEqual(restored.state, .disabled)
        XCTAssertEqual(purchasing.restoreCalls, 0)
    }

    func testRejectsPersonaNamesAndAnonymousIDs() async {
        let purchasing = MockPurchasing()
        let session = enabledSession(purchasing: purchasing)
        session.setUser("alex")
        await session.waitUntilSettled()
        XCTAssertNil(session.currentUserID)
        XCTAssertEqual(session.status, .signedOut)
        session.setUser("$RCAnonymousID:abc")
        await session.waitUntilSettled()
        XCTAssertTrue(purchasing.identifyCalls.isEmpty)
        XCTAssertEqual(purchasing.logOutCalls, 0)
    }

    func testIdentifyUsesCanonicalDetourUUID() async {
        let purchasing = MockPurchasing()
        purchasing.snapshots[alex] = BillingCustomerSnapshot(appUserID: alex, activeEntitlementIDs: ["future"])
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex.uppercased())
        await session.waitUntilSettled()
        XCTAssertEqual(purchasing.identifyCalls.map(\.appUserID), [alex])
        XCTAssertEqual(purchasing.identifyCalls.map(\.apiKey), [publicKey])
        XCTAssertEqual(session.status.state, .ready)
        XCTAssertEqual(session.status.appUserID, alex)
        XCTAssertEqual(session.status.activeEntitlementIDs, ["future"])
    }

    func testLogoutClearsLocalBillingStateWithoutAnonymousSDKLogout() async {
        let purchasing = MockPurchasing()
        purchasing.snapshots[alex] = BillingCustomerSnapshot(appUserID: alex, activeEntitlementIDs: ["future"])
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex)
        await session.waitUntilSettled()
        session.setUser(nil)
        await session.waitUntilSettled()
        XCTAssertEqual(session.status, .signedOut)
        XCTAssertNil(session.currentUserID)
        XCTAssertEqual(session.status.activeEntitlementIDs, [])
        XCTAssertEqual(purchasing.logOutCalls, 0)
        let restored = await session.restorePurchases()
        XCTAssertEqual(restored, .signedOut)
        XCTAssertEqual(purchasing.restoreCalls, 0)
        let refreshed = await session.refreshStatus()
        XCTAssertEqual(refreshed, .signedOut)
        XCTAssertEqual(purchasing.refreshCalls, 0)
    }

    func testSwitchingUsersDropsStaleIdentifyResults() async {
        let purchasing = MockPurchasing()
        purchasing.delayNanosecondsByUser[alex] = 150_000_000
        purchasing.snapshots[alex] = BillingCustomerSnapshot(appUserID: alex, activeEntitlementIDs: ["alex-only"])
        purchasing.snapshots[sam] = BillingCustomerSnapshot(appUserID: sam, activeEntitlementIDs: ["sam-only"])
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex)
        session.setUser(sam)
        await session.waitUntilSettled()
        try? await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(session.currentUserID, sam)
        XCTAssertEqual(session.status.appUserID, sam)
        XCTAssertEqual(session.status.activeEntitlementIDs, ["sam-only"])
        XCTAssertFalse(session.status.activeEntitlementIDs.contains("alex-only"))
        XCTAssertEqual(purchasing.logOutCalls, 0)
    }

    func testLogoutDuringIdentifyDoesNotApplyPreviousUser() async {
        let purchasing = MockPurchasing()
        purchasing.delayNanosecondsByUser[alex] = 150_000_000
        purchasing.snapshots[alex] = BillingCustomerSnapshot(appUserID: alex, activeEntitlementIDs: ["alex-only"])
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex)
        session.setUser(nil)
        await session.waitUntilSettled()
        try? await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(session.status, .signedOut)
        XCTAssertNil(session.currentUserID)
        XCTAssertEqual(purchasing.logOutCalls, 0)
    }

    func testMismatchedSnapshotIsRejected() async {
        let purchasing = MockPurchasing()
        purchasing.snapshots[alex] = BillingCustomerSnapshot(appUserID: sam, activeEntitlementIDs: ["sam-only"])
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex)
        await session.waitUntilSettled()
        XCTAssertEqual(session.status.state, .failed)
        XCTAssertEqual(session.status.activeEntitlementIDs, [])
    }

    func testRestoreRunsOnlyForIdentifiedUser() async {
        let purchasing = MockPurchasing()
        purchasing.snapshots[alex] = BillingCustomerSnapshot(appUserID: alex, activeEntitlementIDs: ["future"])
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex)
        await session.waitUntilSettled()
        let restored = await session.restorePurchases()
        XCTAssertEqual(purchasing.restoreCalls, 1)
        XCTAssertEqual(restored.state, .ready)
        XCTAssertEqual(restored.appUserID, alex)
    }

    func testProIsOnlyClaimedOnceBillingKnows() async {
        let disabled = BillingSession(configuration: .disabled, purchasing: MockPurchasing())
        disabled.setUser(alex)
        XCTAssertNil(disabled.proClaim)

        let failing = MockPurchasing()
        failing.identifyError = BillingPurchasingError.unavailable
        let failed = enabledSession(purchasing: failing)
        failed.setUser(alex)
        await failed.waitUntilSettled()
        XCTAssertNil(failed.proClaim)

        let purchasing = MockPurchasing()
        let session = enabledSession(purchasing: purchasing)
        session.setUser(alex)
        XCTAssertNil(session.proClaim)
        await session.waitUntilSettled()
        XCTAssertEqual(session.proClaim, false)
    }

    func testProSyncSendsEachClaimOnceAndReportsChanges() async {
        let sync = ProSync()
        var sent: [Bool] = []
        let echo: (Bool) async throws -> Bool = { sent.append($0); return $0 }

        var changed = await sync.sync(userID: alex, claim: nil, send: echo)
        XCTAssertFalse(changed)
        XCTAssertTrue(sent.isEmpty)
        changed = await sync.sync(userID: alex, claim: false, send: echo)
        XCTAssertFalse(changed)
        changed = await sync.sync(userID: alex, claim: false, foreground: true, send: echo)
        XCTAssertEqual(sent, [false])
        changed = await sync.sync(userID: alex, claim: true, send: echo)
        XCTAssertTrue(changed)
        changed = await sync.sync(userID: alex, claim: true, foreground: true, send: echo)
        XCTAssertFalse(changed)
        XCTAssertEqual(sent, [false, true])

        // A renewal leaves the claim alone, so a much later return says yes again.
        let later = Date().addingTimeInterval(ProSync.renewalCheck + 1)
        changed = await sync.sync(userID: alex, claim: true, foreground: true, now: later, send: echo)
        XCTAssertFalse(changed)
        XCTAssertEqual(sent, [false, true, true])
    }

    func testProSyncTriesAgainAfterAFailure() async {
        let sync = ProSync()
        var calls = 0
        var changed = await sync.sync(userID: alex, claim: true) { _ in
            calls += 1
            throw TransportError.offline
        }
        XCTAssertFalse(changed)
        changed = await sync.sync(userID: alex, claim: true, foreground: true) { _ in
            calls += 1
            return true
        }
        XCTAssertTrue(changed)
        XCTAssertEqual(calls, 2)
    }

    func testProSyncIgnoresAReplyForThePreviousAccount() async {
        let sync = ProSync()
        var samChanged = true
        let alexChanged = await sync.sync(userID: alex, claim: true) { _ in
            // The account switches while Alex's request is still out.
            samChanged = await sync.sync(userID: sam, claim: false) { _ in false }
            return true
        }
        XCTAssertFalse(alexChanged)
        XCTAssertFalse(samChanged)
        var calls = 0
        _ = await sync.sync(userID: sam, claim: false) { _ in
            calls += 1
            return false
        }
        XCTAssertEqual(calls, 0)
    }

    private func enabledSession(purchasing: MockPurchasing) -> BillingSession {
        BillingSession(
            configuration: BillingConfiguration(isEnabled: true, publicAPIKey: publicKey),
            purchasing: purchasing
        )
    }
}
