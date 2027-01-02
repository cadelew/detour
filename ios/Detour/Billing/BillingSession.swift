import Foundation
import Observation

/// Who is signed in to billing and what they own. Views can watch it.
@MainActor
@Observable
final class BillingSession {
    static let shared = BillingSession(configuration: .forApp())

    private(set) var status: BillingStatus
    private(set) var currentUserID: String?

    private let configuration: BillingConfiguration
    private let purchasing: BillingPurchasing
    private var desiredUserID: String?
    private var generation: UInt64 = 0
    private var work: Task<Void, Never>?
    private var updates: Task<Void, Never>?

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
        updates?.cancel()
        updates = nil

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

    /// False in default builds: no key, no enable flag, or no SDK.
    var isLive: Bool { liveReady }

    var hasPro: Bool { status.activeEntitlementIDs.contains(PaywallCatalog.entitlementID) }

    /// What to tell our server about Pro. Nil while billing is off, still finding out, or failed,
    /// because "no" would then be a guess that could take a real membership away.
    var proClaim: Bool? { status.state == .ready ? hasPro : nil }

    func offers() async throws -> PaywallOffers {
        await waitUntilSettled()
        guard liveReady, status.state == .ready else { throw BillingPurchasingError.unavailable }
        return try await purchasing.offers()
    }

    func purchase(planID: String) async throws -> BillingStatus {
        guard liveReady, status.state == .ready, let userID = currentUserID else {
            throw BillingPurchasingError.unavailable
        }
        let token = generation
        let snapshot = try await purchasing.purchase(planID: planID)
        apply(snapshot: snapshot, expectedUserID: userID, generation: token)
        return status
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
            listen(userID: userID, generation: token)
        } catch is CancellationError {
            return
        } catch {
            applyFailure(userID: userID, generation: token, error: error)
        }
    }

    /// Renewals, expiries and purchases made on a RevenueCat screen arrive here.
    private func listen(userID: String, generation token: UInt64) {
        guard token == generation else { return }
        let stream = purchasing.customerUpdates()
        updates = Task { [weak self] in
            for await snapshot in stream {
                guard snapshot.appUserID.lowercased() == userID else { continue }
                self?.apply(snapshot: snapshot, expectedUserID: userID, generation: token)
            }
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

struct BillingSyncBody: Encodable, Equatable {
    var claimedPro: Bool
}

struct BillingSyncResponse: Decodable, Equatable {
    var pro: Bool
}

/// Keeps our server's idea of your Pro in step with the store's, since the server enforces the crew limits.
@MainActor
final class ProSync {
    /// A renewal doesn't change the claim, so a long-running app repeats a yes this often.
    static let renewalCheck: TimeInterval = 60 * 60

    private var userID: String?
    private var sent: (claim: Bool, at: Date)?
    private var answer: Bool?
    private var latest = 0

    func reset() {
        userID = nil
        sent = nil
        answer = nil
        latest += 1
    }

    /// Returns true when the server's answer changed, so screens should reload.
    /// A failure is silent and forgotten, so the next call tries again.
    func sync(
        userID: String,
        claim: Bool?,
        foreground: Bool = false,
        now: Date = Date(),
        send: (Bool) async throws -> Bool
    ) async -> Bool {
        if userID != self.userID {
            reset()
            self.userID = userID
        }
        guard let claim else { return false }
        if let sent, sent.claim == claim {
            guard foreground, claim, now.timeIntervalSince(sent.at) >= Self.renewalCheck else { return false }
        }
        sent = (claim, now)
        latest += 1
        let mine = latest
        do {
            let pro = try await send(claim)
            // A newer claim or another account has taken over.
            guard mine == latest else { return false }
            let changed = pro != (answer ?? false)
            answer = pro
            return changed
        } catch {
            if mine == latest { sent = nil }
            return false
        }
    }
}
