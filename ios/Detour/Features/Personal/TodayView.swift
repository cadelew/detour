import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var app
    @Environment(CalendarAvailability.self) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var feed: TodayFeed?
    @State private var loadError: String?
    @State private var showFilters = false
    @State private var loadedUserId: String?
    @State private var pageHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if showFilters {
                    PersonalFilterBar()
                        .transition(.opacity)
                }

                content
            }
            .tabPagePadding()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
        .journalScreen()
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: PersonalRoute.self) { route in
            PersonalDestination(route: route)
        }
        .task(id: loadToken) {
            await load()
        }
        .refreshable {
            await calendar.refresh()
            await app.stats.refresh(app.api)
            await load()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            TopBar()

            AlienHomeRoom(companion: app.companion, stage: GrowthStage.at(xp: totalXP ?? 0), height: roomHeight)

            // Always holds its place, so nothing below moves when the XP arrives.
            StageBar(xp: totalXP ?? 0)
                .opacity(totalXP == nil ? 0 : 1)
                .accessibilityHidden(totalXP == nil)

            HStack {
                Text("Quests")
                    .font(Theme.title(.title2))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(showFilters ? "Done" : "Adjust") {
                    setFilters(!showFilters)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(showFilters ? "Hide window controls" : "Adjust time and budget")
            }
        }
    }

    private var totalXP: Int? { feed?.totalXP ?? app.stats.wallet?.xp }

    /// Short phones get a smaller room, so the quests still show.
    private var roomHeight: CGFloat {
        pageHeight > 0 ? min(360, max(260, pageHeight * 0.52)) : 360
    }

    private func setFilters(_ shown: Bool) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { showFilters = shown }
    }

    @ViewBuilder
    private var content: some View {
        if feed == nil && loadError == nil {
            SkeletonRows()
        } else if let loadError, feed == nil {
            StatusPanel(
                title: "Today is unavailable",
                message: loadError,
                retry: { Task { await load() } }
            )
        } else if let feed {
            VStack(alignment: .leading, spacing: 16) {
                if let loadError {
                    StatusPanel(
                        title: "Showing the last loaded quests",
                        message: loadError,
                        retryTitle: "Refresh",
                        retry: { Task { await load() } }
                    )
                }

                if calendar.freeNowMinutes != nil {
                    calendarStatus
                }

                if let active = feed.active {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        NavigationLink(value: PersonalRoute.session(active)) {
                            ActiveSessionCard(session: active, now: context.date)
                        }
                        .buttonStyle(SquishButtonStyle())
                    }
                }

                if feed.quests.isEmpty {
                    emptyFits
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(feed.quests.prefix(3).enumerated()), id: \.element.id) { index, quest in
                            NavigationLink(value: PersonalRoute.quest(quest.id)) {
                                CompactQuestRow(quest: quest)
                            }
                            .buttonStyle(SquishButtonStyle())
                            .entrance(index)
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: feed.quests.map(\.id))
        }
    }

    @ViewBuilder
    private var calendarStatus: some View {
        if calendar.freeNowMinutes == 0 {
            Text("Busy now")
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.plum)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white, in: Capsule())
        } else if let minutes = calendar.freeNowMinutes {
            HStack {
                Text("Free \(minutes) min")
                    .font(Theme.body(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Button("Use manual time") {
                    calendar.disconnect()
                }
                .buttonStyle(QuietButtonStyle())
            }
            .paperCard(padding: 10)
        }
    }

    private var emptyFits: some View {
        StatusPanel(
            title: "Nothing fits this window",
            retryTitle: "Adjust window",
            retry: { setFilters(true) }
        )
    }

    private var loadToken: String {
        let free = calendar.freeNowMinutes.map(String.init) ?? "manual"
        return "\(app.userId)-\(app.revision)-\(app.profile.minutes)-\(app.profile.budgetCents)-\(app.profile.stepFree)-\(free)"
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            feed = nil
            loadError = nil
            loadedUserId = userId
            PersonalAcceptKeys.shared.bind(userId: userId)
        }
        do {
            let today = try await PersonalAPI.today(app.api)
            guard userId == app.userId else { return }

            var source = today.quests
            var catalogError: String?
            if calendar.freeNowMinutes != nil {
                do {
                    let catalog = try await PersonalAPI.quests(app.api)
                    guard userId == app.userId else { return }
                    source = catalog.quests
                } catch {
                    guard userId == app.userId else { return }
                    catalogError = PersonalFailure.message(for: error)
                    source = today.quests
                }
            }

            let fitted = Array(
                PersonalLogic.fitting(
                    source,
                    profile: app.profile,
                    freeNowMinutes: calendar.freeNowMinutes
                ).prefix(8)
            )
            feed = TodayFeed(quests: fitted, active: today.active, totalXP: today.totalXP)
            loadError = catalogError
        } catch {
            guard userId == app.userId else { return }
            loadError = PersonalFailure.message(for: error)
        }
    }
}

struct PersonalDestination: View {
    var route: PersonalRoute

    var body: some View {
        switch route {
        case .quest(let id):
            QuestDetailView(questId: id)
        case .session(let session):
            QuestSessionView(session: session)
        case .completion(let memory, let totalXP, let coins):
            CompletionView(memory: memory, totalXP: totalXP, coins: coins)
        case .memory(let memory):
            MemoryDetailView(memory: memory)
        case .recap:
            RecapView()
        }
    }
}
