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

                CalendarControlsView()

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
            .padding(16)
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
            await load()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                DetourWordmark()
                Spacer(minLength: 8)
                if let feed {
                    Text(PersonalFormatting.xp(feed.totalXP))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.plum)
                        .accessibilityLabel("\(feed.totalXP) XP collected")
                }
            }

            HStack(alignment: .bottom, spacing: 8) {
                HighlighterHeadline(leading: "Make today", prefix: "a ", highlight: "detour.")
                Spacer(minLength: 0)
                VStack(spacing: 2) {
                    PokeableAlien(companion: app.companion, height: 92)
                    if let companion = app.companion {
                        Text(companion.name)
                            .font(Theme.title(.caption))
                            .foregroundStyle(Theme.plum)
                            .lineLimit(1)
                            .accessibilityHidden(true)
                    }
                }
            }

            if app.reunited, let companion = app.companion {
                Text("\(companion.name) was already on Earth, waiting for you.")
                    .font(Theme.title(.subheadline))
                    .foregroundStyle(Theme.plum)
            }

            HStack {
                Text(windowCopy)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                Button(showFilters ? "Hide window" : "Adjust window") {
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
                    if let featured = feed.quests.first, feed.active == nil {
                        NavigationLink(value: PersonalRoute.quest(featured.id)) {
                            QuestHero(quest: featured)
                        }
                        .buttonStyle(SquishButtonStyle())
                    }

                    let rest = feed.active == nil ? Array(feed.quests.dropFirst()) : feed.quests
                    if !rest.isEmpty {
                        Text(feed.active == nil ? "More ways to spend the time" : "After this quest")
                            .font(Theme.title(.title3))
                            .foregroundStyle(Theme.ink)

                        VStack(spacing: 10) {
                            ForEach(rest) { quest in
                                NavigationLink(value: PersonalRoute.quest(quest.id)) {
                                    CompactQuestRow(quest: quest)
                                }
                                .buttonStyle(SquishButtonStyle())
                            }
                        }
                    } else if feed.active != nil, let only = feed.quests.first {
                        NavigationLink(value: PersonalRoute.quest(only.id)) {
                            CompactQuestRow(quest: only)
                        }
                        .buttonStyle(SquishButtonStyle())
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: feed.quests.map(\.id))
        }
    }

    @ViewBuilder
    private var calendarStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            if calendar.freeNowMinutes == 0 {
                Text("You're busy right now. Later gaps are not available yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
            } else if let minutes = calendar.freeNowMinutes {
                Text("Calendar shows \(minutes) free minutes right now.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
            }

            if let next = calendar.nextFree {
                Text("Next free gap: \(PersonalFormatting.intervalDay(next)), \(PersonalFormatting.intervalClock(next)). That later window is not available now.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            QuietButton(title: "Use manual time") {
                calendar.disconnect()
            }
        }
        .paperCard()
    }

    private var emptyFits: some View {
        StatusPanel(
            title: calendar.freeNowMinutes == 0 ? "Nothing fits this busy moment" : "Nothing fits this window",
            message: calendar.freeNowMinutes == 0
                ? "Today still keeps your active quest and XP. Try a shorter task after this busy block, or switch to manual time."
                : "Try a longer window or a 15-minute quest. Detour only shows tasks that still fit.",
            retryTitle: "Adjust window",
            retry: { showFilters = true }
        )
    }

    private var windowCopy: String {
        if let free = calendar.freeNowMinutes {
            let window = PersonalLogic.effectiveWindow(profileMinutes: app.profile.minutes, freeNowMinutes: free)
            if free == 0 {
                return "Busy now · profile window \(app.profile.minutes) min"
            }
            return "Fits \(window) minutes right now."
        }
        return PersonalFormatting.windowCopy(app.profile.minutes)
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
        case .completion(let memory, let totalXP):
            CompletionView(memory: memory, totalXP: totalXP)
        case .memory(let memory):
            MemoryDetailView(memory: memory)
        case .recap:
            RecapView()
        }
    }
}
