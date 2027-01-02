import Foundation

#if canImport(RevenueCat)
import RevenueCat

/// Live RevenueCat adapter. Custom App User IDs only: configure with the Detour UUID and never call `logOut()`.
@MainActor
final class RevenueCatPurchasing: BillingPurchasing {
    var isAvailable: Bool { true }

    func identify(apiKey: String, appUserID: String) async throws -> BillingCustomerSnapshot {
        if !Purchases.isConfigured {
            #if DEBUG
            Purchases.logLevel = .debug
            #endif
            Purchases.configure(with: Configuration.Builder(withAPIKey: apiKey).with(appUserID: appUserID).build())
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

    private var packages: [String: Package] = [:]

    func customerUpdates() -> AsyncStream<BillingCustomerSnapshot> {
        guard Purchases.isConfigured else { return AsyncStream { $0.finish() } }
        let stream = Purchases.shared.customerInfoStream
        return AsyncStream { continuation in
            let task = Task { @MainActor in
                for await info in stream {
                    continuation.yield(self.snapshot(from: info))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func offers() async throws -> PaywallOffers {
        guard Purchases.isConfigured else { throw BillingPurchasingError.unavailable }
        let offerings = try await Purchases.shared.offerings()
        let base = offerings.offering(identifier: PaywallCatalog.standardOfferingID) ?? offerings.current
        // Packages set up as custom still count if their product is named yearly or monthly.
        let annual = base?.annual ?? base?.availablePackages.first { $0.storeProduct.productIdentifier == "yearly" }
        let monthly = base?.monthly ?? base?.availablePackages.first { $0.storeProduct.productIdentifier == "monthly" }
        let welcome = offerings.offering(identifier: PaywallCatalog.welcomeOfferingID)?.annual

        packages = [:]
        var result = PaywallOffers(standard: [], welcome: nil)
        for package in [annual, monthly].compactMap({ $0 }) {
            result.standard.append(await plan(from: package, isAnnual: package === annual, isWelcome: false))
        }
        if let welcome {
            result.welcome = await plan(from: welcome, isAnnual: true, isWelcome: true)
        }
        return result
    }

    func purchase(planID: String) async throws -> BillingCustomerSnapshot {
        guard let package = packages[planID] else { throw BillingPurchasingError.unavailable }
        let result = try await Purchases.shared.purchase(package: package)
        if result.userCancelled { throw BillingPurchasingError.cancelled }
        return snapshot(from: result.customerInfo)
    }

    private func plan(from package: Package, isAnnual: Bool, isWelcome: Bool) async -> PaywallPlan {
        let product = package.storeProduct
        packages[product.productIdentifier] = package

        // Only promise a trial the store will actually give this person.
        var trialDays: Int?
        if let intro = product.introductoryDiscount, intro.paymentMode == .freeTrial,
           await Purchases.shared.checkTrialOrIntroDiscountEligibility(product: product) == .eligible {
            trialDays = Self.days(in: intro.subscriptionPeriod)
        }

        return PaywallPlan(
            id: product.productIdentifier,
            term: isAnnual ? .annual : .monthly,
            price: product.localizedPriceString,
            perMonth: isAnnual ? product.localizedPricePerMonth : nil,
            trialDays: trialDays,
            isWelcome: isWelcome
        )
    }

    private static func days(in period: SubscriptionPeriod) -> Int {
        switch period.unit {
        case .day: return period.value
        case .week: return period.value * 7
        case .month: return period.value * 30
        case .year: return period.value * 365
        }
    }

    private func snapshot(from info: CustomerInfo) -> BillingCustomerSnapshot {
        BillingCustomerSnapshot(
            appUserID: Purchases.shared.appUserID,
            activeEntitlementIDs: Array(info.entitlements.active.keys)
        )
    }
}
#endif
