import Foundation

@MainActor
protocol BillingPurchasing: AnyObject {
    var isAvailable: Bool { get }

    /// Identify with a custom App User ID. Implementations must configure with that ID and must not create anonymous users.
    func identify(apiKey: String, appUserID: String) async throws -> BillingCustomerSnapshot

    func refreshCustomerInfo() async throws -> BillingCustomerSnapshot

    /// Future restore seam. Call only from a later user-initiated restore control.
    func restorePurchases() async throws -> BillingCustomerSnapshot
}

@MainActor
final class DisabledPurchasing: BillingPurchasing {
    var isAvailable: Bool { false }

    func identify(apiKey: String, appUserID: String) async throws -> BillingCustomerSnapshot {
        throw BillingPurchasingError.unavailable
    }

    func refreshCustomerInfo() async throws -> BillingCustomerSnapshot {
        throw BillingPurchasingError.unavailable
    }

    func restorePurchases() async throws -> BillingCustomerSnapshot {
        throw BillingPurchasingError.unavailable
    }
}

enum BillingPurchasingError: Error, Equatable {
    case unavailable
}

enum BillingPurchasingFactory {
    @MainActor
    static func makeDefault() -> BillingPurchasing {
        #if canImport(RevenueCat)
        RevenueCatPurchasing()
        #else
        DisabledPurchasing()
        #endif
    }
}
