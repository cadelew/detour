import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var app
    @Environment(CalendarAvailability.self) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var feed: TodayFeed?
    @State private var loadError: String?
    @State private var isLoading = false
    @State private var filterError: String?
    @State private var savingFilters = false
    @State private var showFilters = false
    @State private var loadedUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if showFilters {
                    PersonalFilterBar(
                        showCategory: false,
                        category: nil,
                        onCategory: nil,
                        saving: savingFilters,
                        error: filterError,
                        onChange: saveProfile
                    )
                }

                content
            }
            .tabPagePadding()
        }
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

            AlienHomeRoom(companion: app.companion, stage: GrowthStage.at(xp: feed?.totalXP ?? 0))

            if let feed {
                StageBar(xp: feed.totalXP)
            }

            HStack {
                Text("Quests")
                    .font(Theme.title(.title2))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(showFilters ? "Done" : "Adjust") {
                    showFilters.toggle()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum)
                .frame(minHeight: 44)
                .accessibilityLabel(showFilters ? "Hide window controls" : "Adjust time and budget")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && feed == nil {
            LoadingPanel(label: "Finding quests that fit this window")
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
                        ForEach(feed.quests.prefix(3)) { quest in
                            NavigationLink(value: PersonalRoute.quest(quest.id)) {
                                CompactQuestRow(quest: quest)
                            }
                            .buttonStyle(SquishButtonStyle())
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
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white, in: Capsule())
        } else if let minutes = calendar.freeNowMinutes {
            VStack(alignment: .leading, spacing: 8) {
                Text("Calendar shows \(minutes) free minutes right now.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                QuietButton(title: "Use manual time") {
                    calendar.disconnect()
                }
            }
            .paperCard()
        }
    }

    private var emptyFits: some View {
        StatusPanel(
            title: "Nothing fits this window",
            message: "Try a longer window or a 15-minute quest.",
            retryTitle: "Adjust window",
            retry: { showFilters = true }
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
        isLoading = true
        defer { isLoading = false }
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

    private func saveProfile(_ profile: Profile) async {
        savingFilters = true
        filterError = nil
        defer { savingFilters = false }
        do {
            try await app.saveProfile(profile)
        } catch {
            filterError = PersonalFailure.message(for: error)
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
