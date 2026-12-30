import Foundation

struct BillingCustomerSnapshot: Equatable, Sendable {
    var appUserID: String
    var activeEntitlementIDs: [String]
}

struct BillingStatus: Equatable, Sendable {
    enum State: String, Equatable, Sendable {
        case disabled
        case signedOut
        case identifying
        case ready
        case failed
    }

    var state: State
    var appUserID: String?
    var activeEntitlementIDs: [String]
    var lastError: String?

    static let disabled = BillingStatus(
        state: .disabled,
        appUserID: nil,
        activeEntitlementIDs: [],
        lastError: nil
    )

    static let signedOut = BillingStatus(
        state: .signedOut,
        appUserID: nil,
        activeEntitlementIDs: [],
        lastError: nil
    )

    static func identifying(userID: String) -> BillingStatus {
        BillingStatus(state: .identifying, appUserID: userID, activeEntitlementIDs: [], lastError: nil)
    }

    static func ready(snapshot: BillingCustomerSnapshot) -> BillingStatus {
        BillingStatus(
            state: .ready,
            appUserID: snapshot.appUserID,
            activeEntitlementIDs: snapshot.activeEntitlementIDs.sorted(),
            lastError: nil
        )
    }

    static func failed(userID: String, message: String) -> BillingStatus {
        BillingStatus(state: .failed, appUserID: userID, activeEntitlementIDs: [], lastError: message)
    }
}
