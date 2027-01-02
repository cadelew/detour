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
                StreakPill(streak: app.stats.streak, owner: app.userId)
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("streak-open")

            Button { openTab(.shop) } label: {
                CoinPill(coins: app.stats.wallet?.coins, owner: app.userId)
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

/// Every tab has its own top bar. What the visible one last showed lives here, so a change
/// is felt once, on the tab you are looking at.
@MainActor
private enum TopBarMemory {
    static var coins: [String: Int] = [:]
    static var lit: [String: Bool] = [:]
}

/// Stands where a number will be, so nothing reads as zero before it has loaded.
private struct NumberPlaceholder: View {
    var body: some View {
        Capsule()
            .fill(Theme.ink.opacity(0.12))
            .frame(width: 24, height: 10)
    }
}

/// Your coins. Pops with a tick when they go up; only rolls when they go down.
private struct CoinPill: View {
    var coins: Int?
    var owner: String
    @State private var shown: Int?
    @State private var visible = false
    @State private var pops = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Theme.sun)
                .overlay(Circle().strokeBorder(Color(denHex: 0xD99A2B), lineWidth: 2))
                .frame(width: 14, height: 14)
            if let coins {
                CountingText(value: shown ?? TopBarMemory.coins[owner] ?? coins)
                    .foregroundStyle(Theme.ink)
            } else {
                NumberPlaceholder()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(coins.map { "\($0) coins" } ?? "Coins loading")
        .topBarPill()
        .keyframeAnimator(initialValue: CGFloat(1), trigger: pops) { [reduceMotion] view, scale in
            view.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            SpringKeyframe(1.16, duration: 0.18)
            SpringKeyframe(1, duration: 0.3)
        }
        .onAppear {
            visible = true
            settle()
        }
        .onDisappear { visible = false }
        .onChange(of: coins) { settle() }
    }

    private func settle() {
        guard visible, let coins else { return }
        if let before = TopBarMemory.coins[owner], coins > before {
            pops += 1
            Haptics.tick()
        }
        TopBarMemory.coins[owner] = coins
        shown = coins
    }
}

private struct StreakPill: View {
    var streak: StreakStatus?
    var owner: String
    @State private var visible = false
    @State private var bounces = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        StreakLabel(streak: streak, bounces: bounces)
            .topBarPill()
            .onAppear {
                visible = true
                settle()
            }
            .onDisappear { visible = false }
            .onChange(of: streak?.doneToday) { settle() }
    }

    private func settle() {
        guard visible, let lit = streak?.doneToday else { return }
        if lit, TopBarMemory.lit[owner] == false {
            if !reduceMotion { bounces += 1 }
            Haptics.tick()
        }
        TopBarMemory.lit[owner] = lit
    }
}

/// A flame and the day count. Gray until today has a detour.
struct StreakLabel: View {
    var streak: StreakStatus?
    /// Goes up to make the flame jump.
    var bounces = 0

    var body: some View {
        let lit = streak?.doneToday == true
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(lit ? Color(denHex: 0xF2803A) : Theme.ink.opacity(0.3))
                .symbolEffect(.bounce, value: bounces)
            if let streak {
                CountingText(value: streak.current)
                    .foregroundStyle(Theme.ink)
            } else {
                NumberPlaceholder()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(streak.map { "\($0.current) day streak, \(lit ? "done today" : "not done today")" } ?? "Streak loading")
    }
}

/// Your alien from the shoulders up, for small round places.
struct AlienFace: View {
    var companion: Companion?

    var body: some View {
        GeometryReader { geo in
            AlienView(companion: companion)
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
