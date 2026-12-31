import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch app.phase {
            case .launching:
                LaunchView()
            case .unavailable(let message):
                UnavailableView(message: message)
            case .signedOut:
                WelcomeFlowView()
            case .onboarding:
                OnboardingCompletionView()
            case .ready:
                if app.isReplayingOnboarding {
                    ReplayOnboardingView()
                } else {
                    MainTabView()
                        .id(app.userId)
                }
            }
        }
        .fontDesign(.rounded)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: app.phase)
        .environment(app.calendarAvailability)
        .task {
            await app.bootstrap()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await app.refreshCalendar() }
        }
        .onChange(of: app.userId) { _, _ in
            Task { await app.refreshCalendar() }
        }
    }
}

struct LaunchView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack {
            WallView()
            VStack(spacing: Theme.rhythm * 2) {
                AlienView(alien: app.companion?.alien ?? .sunny, coat: app.companion?.coat ?? .original).frame(width: 130)
                DetourWordmark(size: .largeTitle)
                Text("Opening a real local session.")
                    .font(Theme.body())
                    .foregroundStyle(Theme.inkSoft)
                ProgressView()
                    .tint(Theme.ink)
                    .accessibilityLabel("Loading")
            }
        }
    }
}

struct UnavailableView: View {
    let message: String

    var body: some View {
        EditorialScreen {
            DetourWordmark()
            Text("Configuration unavailable")
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(Theme.body())
                .foregroundStyle(Theme.ink)
            Text("This slice talks only to the local Debug simulator API. Production sign-in is not wired.")
                .font(Theme.body(.callout))
                .foregroundStyle(Theme.inkSoft)
        }
    }
}
