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
            Task {
                await app.renewSessionIfStale()
                await app.refreshCalendar()
            }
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
                AlienView(companion: app.companion)
                    .frame(width: 130)
                    .entrance(0)
                DetourWordmark(size: .largeTitle)
                    .entrance(2)
                ProgressView()
                    .tint(Theme.ink)
                    .accessibilityLabel("Loading")
                    .entrance(4)
            }
        }
    }
}

struct UnavailableView: View {
    let message: String

    var body: some View {
        EditorialScreen {
            DetourWordmark()
            Text("Detour can't start")
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
            Text("This version of the app can't sign you in. Update Detour and try again.")
                .font(Theme.body())
                .foregroundStyle(Theme.ink)
            #if DEBUG
            Text(message)
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)
            #endif
        }
    }
}
