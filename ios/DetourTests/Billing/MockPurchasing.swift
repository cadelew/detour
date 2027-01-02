import Foundation
@testable import Detour

@MainActor
final class MockPurchasing: BillingPurchasing {
    var isAvailable = true
    var identifyCalls: [(apiKey: String, appUserID: String)] = []
    var refreshCalls = 0
    var restoreCalls = 0
    var logOutCalls = 0
    var delayNanosecondsByUser: [String: UInt64] = [:]
    var snapshots: [String: BillingCustomerSnapshot] = [:]
    var identifyError: Error?
    var currentAppUserID: String?

    func identify(apiKey: String, appUserID: String) async throws -> BillingCustomerSnapshot {
        identifyCalls.append((apiKey, appUserID))
        if let delay = delayNanosecondsByUser[appUserID], delay > 0 {
            try await Task.sleep(nanoseconds: delay)
        }
        if let identifyError {
            throw identifyError
        }
        currentAppUserID = appUserID
        return snapshots[appUserID] ?? BillingCustomerSnapshot(appUserID: appUserID, activeEntitlementIDs: [])
    }

    func refreshCustomerInfo() async throws -> BillingCustomerSnapshot {
        refreshCalls += 1
        let userID = currentAppUserID ?? ""
        return snapshots[userID] ?? BillingCustomerSnapshot(appUserID: userID, activeEntitlementIDs: [])
    }

    func restorePurchases() async throws -> BillingCustomerSnapshot {
        restoreCalls += 1
        let userID = currentAppUserID ?? ""
        return snapshots[userID] ?? BillingCustomerSnapshot(appUserID: userID, activeEntitlementIDs: [])
    }

    var offersResult = PaywallOffers(standard: [], welcome: nil)
    var purchaseCalls: [String] = []
    var purchaseError: Error?
    var entitlementsAfterPurchase = [PaywallCatalog.entitlementID]

    func offers() async throws -> PaywallOffers {
        offersResult
    }

    func purchase(planID: String) async throws -> BillingCustomerSnapshot {
        purchaseCalls.append(planID)
        if let purchaseError { throw purchaseError }
        return BillingCustomerSnapshot(appUserID: currentAppUserID ?? "", activeEntitlementIDs: entitlementsAfterPurchase)
    }

    /// Present so tests can prove the session never asks the SDK to log out into an anonymous ID.
    func logOut() {
        logOutCalls += 1
        currentAppUserID = "$RCAnonymousID:mock"
    }
}
