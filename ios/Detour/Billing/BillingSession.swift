import Foundation

/// Host identity seam for later RevenueCat wiring. Default builds stay disabled and make no network calls.
@MainActor
final class BillingSession {
    static let shared = BillingSession()

    private(set) var status: BillingStatus
    private(set) var currentUserID: String?

    private let configuration: BillingConfiguration
    private let purchasing: BillingPurchasing
    private var desiredUserID: String?
    private var generation: UInt64 = 0
    private var work: Task<Void, Never>?

    init(
        configuration: BillingConfiguration = .load(),
        purchasing: BillingPurchasing? = nil
    ) {
        let purchasing = purchasing ?? BillingPurchasingFactory.makeDefault()
        self.configuration = configuration
        self.purchasing = purchasing
        self.status = configuration.isActive && purchasing.isAvailable ? .signedOut : .disabled
    }

    /// Call on every identity change, including logout. Pass the authenticated Detour user UUID, or `nil` when signed out.
    func setUser(_ userID: String?) {
        let next = BillingIdentity.authenticatedUserID(from: userID)
        if next == desiredUserID, status.state != .failed {
            return
        }

        desiredUserID = next
        currentUserID = next
        generation += 1
        let token = generation
        work?.cancel()
        work = nil

        guard let next else {
            status = liveReady ? .signedOut : .disabled
            return
        }

        guard liveReady, let apiKey = configuration.publicAPIKey else {
            status = .disabled
            return
        }

        status = .identifying(userID: next)
        work = Task { [weak self] in
            await self?.identify(userID: next, apiKey: apiKey, generation: token)
        }
    }

    /// Future status seam. Does nothing while disabled, signed out, or identifying a different user.
    func refreshStatus() async -> BillingStatus {
        await runCustomerInfoFetch(restore: false)
    }

    /// Future restore seam. Does not start a purchase and stays idle unless a user is identified.
    func restorePurchases() async -> BillingStatus {
        await runCustomerInfoFetch(restore: true)
    }

    func waitUntilSettled() async {
        await work?.value
    }

    private var liveReady: Bool {
        configuration.isActive && purchasing.isAvailable
    }

    private func identify(userID: String, apiKey: String, generation token: UInt64) async {
        do {
            let snapshot = try await purchasing.identify(apiKey: apiKey, appUserID: userID)
            apply(snapshot: snapshot, expectedUserID: userID, generation: token)
        } catch is CancellationError {
            return
        } catch {
            applyFailure(userID: userID, generation: token, error: error)
        }
    }

    private func runCustomerInfoFetch(restore: Bool) async -> BillingStatus {
        guard liveReady, status.state == .ready, let userID = currentUserID else {
            return status
        }

        let token = generation
        do {
            let snapshot = restore
                ? try await purchasing.restorePurchases()
                : try await purchasing.refreshCustomerInfo()
            apply(snapshot: snapshot, expectedUserID: userID, generation: token)
        } catch is CancellationError {
            return status
        } catch {
            applyFailure(userID: userID, generation: token, error: error)
        }
        return status
    }

    private func apply(snapshot: BillingCustomerSnapshot, expectedUserID: String, generation token: UInt64) {
        guard token == generation, desiredUserID == expectedUserID else { return }
        guard snapshot.appUserID.lowercased() == expectedUserID else {
            status = .failed(userID: expectedUserID, message: "Billing identity did not match the signed-in user.")
            return
        }
        status = .ready(snapshot: BillingCustomerSnapshot(
            appUserID: expectedUserID,
            activeEntitlementIDs: snapshot.activeEntitlementIDs
        ))
    }

    private func applyFailure(userID: String, generation token: UInt64, error: Error) {
        guard token == generation, desiredUserID == userID else { return }
        status = .failed(userID: userID, message: error.localizedDescription)
    }
}
