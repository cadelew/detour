import RevenueCatUI
import SwiftUI

/// Settings: members manage their plan in RevenueCat's Customer Center; everyone else can upgrade or restore.
struct SubscriptionSection: View {
    @State private var showCustomerCenter = false
    @State private var showPaywall = false
    @State private var message: String?
    @State private var restoring = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            ProfileGroup(title: "Detour Pro") {
                if BillingSession.shared.hasPro {
                    Button { showCustomerCenter = true } label: {
                        ProfileRow(symbol: "star.fill", fill: Theme.lime, title: "Manage subscription")
                    }
                    .buttonStyle(SquishButtonStyle())
                    .accessibilityIdentifier("manage-subscription")
                } else {
                    Button { showPaywall = true } label: {
                        ProfileRow(symbol: "star.fill", fill: Theme.lime, title: "Get Detour Pro")
                    }
                    .buttonStyle(SquishButtonStyle())
                    ProfileDivider()
                    Button {
                        Task { await restore() }
                    } label: {
                        ProfileRow(
                            symbol: "arrow.clockwise",
                            fill: Theme.sky,
                            title: restoring ? "Restoring…" : "Restore purchases",
                            chevron: false
                        )
                    }
                    .buttonStyle(SquishButtonStyle())
                    .disabled(restoring)
                }
            }
            if let message {
                Text(message)
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.horizontal, 6)
            }
        }
        .sheet(isPresented: $showCustomerCenter) {
            CustomerCenterView()
        }
        .fullScreenCover(isPresented: $showPaywall) {
            DetourPaywall()
        }
    }

    private func restore() async {
        restoring = true
        defer { restoring = false }
        let status = await BillingSession.shared.restorePurchases()
        if status.state != .ready {
            message = "Couldn't reach the store. Try again."
        } else if !BillingSession.shared.hasPro {
            message = "No Pro subscription found for this Apple Account."
        } else {
            message = nil
            Haptics.success()
        }
    }
}
