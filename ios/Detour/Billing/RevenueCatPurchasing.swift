import Foundation

#if canImport(RevenueCat)
import RevenueCat

/// Live RevenueCat adapter. Custom App User IDs only: configure with the Detour UUID and never call `logOut()`.
@MainActor
final class RevenueCatPurchasing: BillingPurchasing {
    var isAvailable: Bool { true }

    func identify(apiKey: String, appUserID: String) async throws -> BillingCustomerSnapshot {
        if !Purchases.isConfigured {
            Purchases.configure(withAPIKey: apiKey, appUserID: appUserID)
            return snapshot(from: try await Purchases.shared.customerInfo())
        }

        if Purchases.shared.appUserID == appUserID {
            return snapshot(from: try await Purchases.shared.customerInfo())
        }

        let result = try await Purchases.shared.logIn(appUserID)
        return snapshot(from: result.customerInfo)
    }

    func refreshCustomerInfo() async throws -> BillingCustomerSnapshot {
        guard Purchases.isConfigured else { throw BillingPurchasingError.unavailable }
        return snapshot(from: try await Purchases.shared.customerInfo())
    }

    func restorePurchases() async throws -> BillingCustomerSnapshot {
        guard Purchases.isConfigured else { throw BillingPurchasingError.unavailable }
        return snapshot(from: try await Purchases.shared.restorePurchases())
    }

    private func snapshot(from info: CustomerInfo) -> BillingCustomerSnapshot {
        BillingCustomerSnapshot(
            appUserID: Purchases.shared.appUserID,
            activeEntitlementIDs: Array(info.entitlements.active.keys)
        )
    }
}
#endif
