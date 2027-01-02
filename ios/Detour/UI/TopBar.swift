import SwiftUI

/// The same bar on every tab: streak and coins on the left, your profile on the right.
struct TopBar<Extra: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openTab) private var openTab
    @State private var showProfile = false
    @State private var showStreak = false
    @ViewBuilder var extra: Extra

    var body: some View {
        HStack(spacing: 8) {
            Button { showStreak = true } label: {
                StreakLabel(streak: app.stats.streak).topBarPill()
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("streak-open")

            Button { openTab(.shop) } label: {
                CoinLabel(amount: app.stats.wallet?.coins ?? 0)
                    .contentTransition(.numericText())
                    .topBarPill()
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("coins-open")
            .accessibilityHint("Opens the shop")

            Spacer(minLength: 0)
            extra

            Button { showProfile = true } label: {
                AlienFace(companion: app.companion)
                    .frame(width: Theme.target, height: Theme.target)
                    .background(.white, in: Circle())
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("profile-settings")
            .accessibilityLabel("Profile")
        }
        .sheet(isPresented: $showProfile) {
            SettingsSheet()
                .environment(\.wall, Theme.sky)
                .environment(app)
                .environment(app.calendarAvailability)
        }
        .sheet(isPresented: $showStreak) {
            StreakView()
                .environment(\.wall, Theme.sun)
                .environment(app)
        }
    }
}

extension TopBar where Extra == EmptyView {
    init() { self.init { EmptyView() } }
}

private extension View {
    func topBarPill() -> some View {
        font(Theme.title(.headline))
            .monospacedDigit()
            .padding(.horizontal, 14)
            .frame(height: Theme.target)
            .background(.white, in: Capsule())
    }
}

/// A flame and the day count. Gray until today has a detour.
struct StreakLabel: View {
    var streak: StreakStatus?

    var body: some View {
        let lit = streak?.doneToday == true
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(lit ? Color(denHex: 0xF2803A) : Theme.ink.opacity(0.3))
            Text("\(streak?.current ?? 0)")
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak?.current ?? 0) day streak, \(lit ? "done today" : "not done today")")
    }
}

/// Your alien from the shoulders up, for small round places.
struct AlienFace: View {
    var companion: Companion?

    var body: some View {
        GeometryReader { geo in
            AlienView(alien: companion?.alien ?? .sunny, coat: companion?.coat ?? .original)
                .frame(width: geo.size.width * 0.78)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .offset(y: geo.size.height * 0.1)
        }
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct OpenTabAction {
    var open: (DetourTab) -> Void = { _ in }
    @MainActor func callAsFunction(_ tab: DetourTab) { open(tab) }
}

private struct OpenTabKey: EnvironmentKey {
    static let defaultValue = OpenTabAction()
}

extension EnvironmentValues {
    var openTab: OpenTabAction {
        get { self[OpenTabKey.self] }
        set { self[OpenTabKey.self] = newValue }
    }
}
