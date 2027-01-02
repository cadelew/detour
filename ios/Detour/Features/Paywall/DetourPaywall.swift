import RevenueCat
import RevenueCatUI
import SwiftUI

/// Shows the paywall designed in the RevenueCat dashboard when the offering has one,
/// and Detour's own screens when it doesn't (or in a preview run).
struct DetourPaywall: View {
    var startsWelcomeDeal = false

    private enum Source {
        case loading
        case dashboard(Offering)
        case ownScreens
        case bought
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var source = Source.loading
    @State private var buying: Package?
    /// A purchase is being checked, so RevenueCat mustn't close the sheet before the success screen.
    @State private var confirming = false

    var body: some View {
        switch source {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.lavender.ignoresSafeArea())
                .overlay(alignment: .topLeading) {
                    CircleIconButton(systemName: "xmark", label: "Close") { dismiss() }
                        .accessibilityIdentifier("paywall-close")
                        .padding(Theme.margin)
                }
                .task { await choose() }
        case .ownScreens:
            PaywallView(startsWelcomeDeal: startsWelcomeDeal)
        case .dashboard(let offering):
            RevenueCatUI.PaywallView(offering: offering, displayCloseButton: true)
                .onPurchaseStarted { buying = $0 }
                .onPurchaseCompleted { info in
                    confirming = true
                    Task { await finish(info, purchased: true) }
                }
                .onRestoreCompleted { info in
                    Task { await finish(info, purchased: false) }
                }
                .onRequestedDismissal {
                    if !confirming { dismiss() }
                }
        case .bought:
            ProSuccessView { dismiss() }
                .background(Theme.lavender.ignoresSafeArea())
                .fontDesign(.rounded)
        }
    }

    private func choose() async {
        // Our own screens handle preview, and also loading errors with a retry button.
        guard !PaywallStore.isPreview, BillingSession.shared.isLive else {
            source = .ownScreens
            return
        }
        await BillingSession.shared.waitUntilSettled()
        guard Purchases.isConfigured, let offerings = try? await Purchases.shared.offerings() else {
            source = .ownScreens
            return
        }
        // Closed while loading: the deal was never seen, so its clock doesn't start.
        guard !Task.isCancelled else { return }
        var offering = offerings.current
        if let welcome = offerings.offering(identifier: PaywallCatalog.welcomeOfferingID) {
            let deal = WelcomeDeal()
            if startsWelcomeDeal { deal.start(userID: app.userId) }
            if deal.end(userID: app.userId) != nil { offering = welcome }
        }
        if let offering, offering.hasPaywall {
            source = .dashboard(offering)
        } else {
            source = .ownScreens
        }
    }

    private func finish(_ info: CustomerInfo, purchased: Bool) async {
        guard let pro = info.entitlements[PaywallCatalog.entitlementID], pro.isActive else {
            if purchased { dismiss() }
            return
        }
        _ = await BillingSession.shared.refreshStatus()
        let confirmed = BillingSession.shared.hasPro
        if purchased, confirmed {
            source = .bought
        } else {
            if confirmed { Haptics.success() }
            dismiss()
        }
        if purchased, pro.periodType == .trial, let start = pro.latestPurchaseDate, let end = pro.expirationDate, let buying {
            let days = Int((end.timeIntervalSince(start) / 86_400).rounded())
            await TrialReminder.schedule(trialDays: days, price: buying.storeProduct.localizedPriceString)
        }
    }
}
