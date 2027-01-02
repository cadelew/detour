import Foundation

@MainActor
protocol BillingPurchasing: AnyObject {
    var isAvailable: Bool { get }

    /// Identify with a custom App User ID. Implementations must configure with that ID and must not create anonymous users.
    func identify(apiKey: String, appUserID: String) async throws -> BillingCustomerSnapshot

    func refreshCustomerInfo() async throws -> BillingCustomerSnapshot

    /// Future restore seam. Call only from a later user-initiated restore control.
    func restorePurchases() async throws -> BillingCustomerSnapshot

    /// The plans on sale. Requires an identified user.
    func offers() async throws -> PaywallOffers

    /// Starts the store's purchase sheet. Call only from a user-initiated button.
    func purchase(planID: String) async throws -> BillingCustomerSnapshot

    /// Every change to the customer's purchases while they stay signed in.
    func customerUpdates() -> AsyncStream<BillingCustomerSnapshot>
}

extension BillingPurchasing {
    func customerUpdates() -> AsyncStream<BillingCustomerSnapshot> {
        AsyncStream { $0.finish() }
    }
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

    func offers() async throws -> PaywallOffers {
        throw BillingPurchasingError.unavailable
    }

    func purchase(planID: String) async throws -> BillingCustomerSnapshot {
        throw BillingPurchasingError.unavailable
    }
}

enum BillingPurchasingError: Error, Equatable {
    case unavailable
    case cancelled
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
