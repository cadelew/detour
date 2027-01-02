import SwiftUI

/// The way into Detour Pro, with the welcome price's clock while it runs.
struct ShopProCard: View {
    var userID: String
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Detour Pro")
                        .font(Theme.title(.title3))
                        .foregroundStyle(Theme.canvas)
                    if let end = WelcomeDeal().end(userID: userID) {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            if context.date < end {
                                Text("Welcome price ends in \(WelcomeDeal.countdown(to: end, from: context.date))")
                                    .font(Theme.body(.footnote).weight(.heavy))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.lime)
                            }
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                LimeCircleCTA(label: "")
                    .accessibilityHidden(true)
            }
            .paperCard(Theme.plum)
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityIdentifier("shop-pro")
    }
}

/// Streak freezes: how many you hold and the button for one more.
struct ShopFreezeCard: View {
    var streak: StreakStatus
    var coins: Int
    var busy: Bool
    /// Goes up when one is bought.
    var pops: Int
    var buy: () -> Void

    @State private var misses = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let full = streak.freezes >= streak.maxFreezes
        let affordable = coins >= streak.freezePrice
        HStack(spacing: 12) {
            popping(Snowflake().frame(width: 48, height: 48))
            VStack(alignment: .leading, spacing: 6) {
                Text("Streak freeze")
                    .font(Theme.title(.headline))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 4) {
                    ForEach(0..<max(streak.maxFreezes, 0), id: \.self) { slot in
                        popping(Snowflake(filled: slot < streak.freezes).frame(width: 18, height: 18))
                    }
                    Text("\(streak.freezes)/\(streak.maxFreezes)")
                        .font(Theme.body(.footnote).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.inkSoft)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(streak.freezes) of \(streak.maxFreezes) held")
            }
            Spacer(minLength: 0)
            Button {
                if affordable {
                    buy()
                } else {
                    misses += 1
                    Haptics.warning()
                    AccessibilityNotification.Announcement("Not enough coins").post()
                }
            } label: {
                Group {
                    if full {
                        Text("Full").foregroundStyle(Theme.inkSoft)
                    } else {
                        CoinLabel(amount: streak.freezePrice)
                    }
                }
                .font(Theme.title(.headline))
                .padding(.horizontal, 16)
                .frame(minWidth: 72, minHeight: Theme.target)
                .background(full || !affordable ? Theme.divider : Theme.sun, in: Capsule())
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(busy || full)
            .shake(trigger: misses)
            .accessibilityIdentifier("shop-freeze")
            .accessibilityLabel(full ? "Full" : "Buy a streak freeze, \(streak.freezePrice) coins")
            .accessibilityValue(full || affordable ? "" : "Not enough coins")
        }
        .paperCard()
    }

    private func popping(_ flake: some View) -> some View {
        flake.keyframeAnimator(initialValue: CGFloat(1), trigger: reduceMotion ? 0 : pops) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            SpringKeyframe(1.35, duration: 0.18)
            SpringKeyframe(1, duration: 0.35, spring: .bouncy)
        }
    }
}
