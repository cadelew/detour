import MapKit
import SwiftUI

struct ExploreView: View {
    @Environment(AppModel.self) private var app
    @Environment(CalendarAvailability.self) private var calendar

    @State private var session = ExploreSession()
    @State private var catalog: [Quest] = []
    @State private var loadError: String?
    @State private var isLoading = false
    @State private var filterError: String?
    @State private var savingFilters = false
    @State private var category: String?
    @State private var query = ""
    @State private var showWindow = false
    @State private var loadedUserId: String?
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                searchRow
                locationRow
                categoryChips
                content
                privacyNotes
                if showWindow {
                    PersonalFilterBar(
                        showCategory: false,
                        category: category,
                        onCategory: { category = $0 },
                        saving: savingFilters,
                        error: filterError,
                        onChange: saveProfile
                    )
                }
            }
            .padding(16)
        }
        .journalScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                DetourWordmark()
            }
        }
        .navigationDestination(for: PersonalRoute.self) { route in
            PersonalDestination(route: route)
        }
        .task(id: loadToken) {
            session.bind(userId: app.userId)
            await load()
        }
        .refreshable {
            await load()
        }
        .onChange(of: app.userId) { _, userId in
            session.bind(userId: userId)
            catalog = []
            category = nil
            query = ""
            camera = .automatic
        }
        .onChange(of: category) { _, _ in
            rematchVisible()
        }
        .onChange(of: calendar.freeNowMinutes) { _, _ in
            rematchVisible()
        }
        .onChange(of: session.origin) { _, origin in
            updateCamera(for: origin)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Explore")
                .font(.system(.largeTitle, design: .serif))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Real-life quests, new spots, and ways to make the most of wherever you are.")
                .font(.body)
                .foregroundStyle(Theme.ink.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.ink.opacity(0.45))
                .accessibilityHidden(true)
            TextField("Search a city, park, or address", text: $query)
                .textInputAutocapitalization(.words)
                .submitLabel(.search)
                .onSubmit {
                    Task { await runSearch() }
                }
                .accessibilityLabel("Search anywhere")
            Button("Search") {
                Task { await runSearch() }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.forest)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .accessibilityLabel("Search this place")
        }
        .padding(.horizontal, 12)
        .background(Color.white.opacity(0.78))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.forest.opacity(0.12), lineWidth: 1)
        )
    }

    private var locationRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button("Use my location") {
                    Task { await useLocation() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(minHeight: Theme.target)
                .accessibilityHint("Asks once for location permission and takes a single fix")

                Spacer(minLength: 8)

                Button("Reset place") {
                    session.reset()
                    query = ""
                    camera = .automatic
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(minHeight: Theme.target)
                .disabled(session.origin == nil && query.isEmpty)
                .accessibilityHint("Clears the in-memory place and nearby ideas")

                Button(showWindow ? "Hide window" : "Window") {
                    showWindow.toggle()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(minHeight: Theme.target)
            }

            if let origin = session.origin {
                Text(originCopy(origin))
                    .font(.footnote)
                    .foregroundStyle(Theme.forest)
            } else {
                Text("Search anywhere or tap the map to drop a pin. GPS stays off until you choose Use my location.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if session.locationStatus == .denied {
                Text("Location is off. Manual search and dropped pins still work.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink)
            } else if session.locationStatus == .unavailable {
                Text("A location fix is unavailable. Manual search still works.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink)
            } else if case .ready(let approximate) = session.locationStatus, approximate {
                Text("Using an approximate location from this device.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink)
            }
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ExploreCategoryChip(title: "All", symbol: nil, selected: category == nil) {
                    category = nil
                }
                ForEach(PersonalLogic.categories, id: \.self) { value in
                    ExploreCategoryChip(
                        title: PersonalFormatting.category(value),
                        symbol: ExploreChrome.symbol(for: value),
                        selected: category == value
                    ) {
                        category = value
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Category")
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && catalog.isEmpty && loadError == nil {
            LoadingPanel(label: "Loading self-guided quests")
        } else if let loadError, catalog.isEmpty {
            StatusPanel(
                title: "Explore is unavailable",
                message: loadError,
                retry: { Task { await load() } }
            )
        } else {
            VStack(alignment: .leading, spacing: 16) {
                if let loadError {
                    StatusPanel(
                        title: "Showing the last loaded quests",
                        message: loadError,
                        retryTitle: "Refresh",
                        retry: { Task { await load() } }
                    )
                }

                mapBlock

                if session.isSearching {
                    LoadingPanel(label: "Looking up real places nearby")
                } else if let searchMessage = session.searchMessage {
                    Text(searchMessage)
                        .font(.footnote)
                        .foregroundStyle(Theme.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }

                portableList
            }
        }
    }

    private var mapBlock: some View {
        ZStack(alignment: .bottom) {
            ExploreMapCanvas(
                camera: $camera,
                origin: session.origin,
                matches: session.matches,
                selectedMatchId: session.selectedMatchId,
                onSelect: { match in
                    session.selectedMatchId = match.id
                },
                onDropPin: { point in
                    Task { await dropPin(point) }
                }
            )

            if let match = session.selectedMatch {
                NavigationLink(value: PersonalRoute.quest(match.quest.id)) {
                    ExploreSelectionCard(match: match)
                }
                .buttonStyle(.plain)
                .padding(12)
            }
        }
    }

    @ViewBuilder
    private var portableList: some View {
        let visible = visibleQuests
        VStack(alignment: .leading, spacing: 12) {
            Text("Self-guided quests")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)

            if visible.isEmpty {
                StatusPanel(
                    title: catalog.isEmpty ? "No quests in this window" : "Nothing fits this window",
                    message: emptyMessage,
                    retryTitle: catalog.isEmpty ? "Refresh" : "Show all categories",
                    retry: {
                        if catalog.isEmpty {
                            Task { await load() }
                        } else {
                            category = nil
                        }
                    }
                )
            } else {
                ForEach(visible) { quest in
                    NavigationLink(value: PersonalRoute.quest(quest.id)) {
                        CompactQuestRow(quest: quest)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var privacyNotes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ExplorePrivacy.appleMapsDisclosure)
            Text(ExplorePrivacy.locationDisclosure)
            Text(ExplorePrivacy.memoryOnlyDisclosure)
        }
        .font(.caption)
        .foregroundStyle(Theme.ink.opacity(0.62))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var visibleQuests: [Quest] {
        let categorized = PersonalLogic.filter(catalog, category: category)
        return PersonalLogic.fitting(
            categorized,
            profile: app.profile,
            freeNowMinutes: calendar.freeNowMinutes
        )
    }

    private var emptyMessage: String {
        if calendar.freeNowMinutes == 0 {
            return "Your calendar is busy right now. Self-guided quests return when a gap opens, or switch back to manual time in Settings."
        }
        if catalog.isEmpty {
            return "Refresh to load portable quests. Explore still works offline for choices already on this screen."
        }
        return "Clear the category filter or widen your time window. Portable quests stay available without a map pin."
    }

    private var loadToken: String {
        "\(app.userId)-\(app.revision)-\(app.profile.minutes)-\(app.profile.budgetCents)-\(app.profile.stepFree)"
    }

    private func originCopy(_ origin: ExploreOrigin) -> String {
        switch origin.source {
        case .search:
            return "Searching near \(origin.label). This place stays on this device."
        case .pin:
            return "Using a dropped pin. GPS was not used."
        case .location:
            return origin.approximate
                ? "Using an approximate one-time location. Live following is off."
                : "Using a one-time location fix. Live following is off."
        }
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            catalog = []
            loadError = nil
            category = nil
            loadedUserId = userId
            session.bind(userId: userId)
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let next = try await PersonalAPI.quests(app.api)
            guard userId == app.userId else { return }
            catalog = next.quests
            loadError = nil
            rematchVisible()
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

    private func runSearch() async {
        await session.search(
            query: query,
            quests: visibleQuests.map(\.exploreSnapshot),
            radiusM: ExploreMatching.searchRadiusM(profileRadiusM: app.profile.radiusM),
            windowMinutes: PersonalLogic.effectiveWindow(
                profileMinutes: app.profile.minutes,
                freeNowMinutes: calendar.freeNowMinutes
            ),
            stepFree: app.profile.stepFree
        )
    }

    private func dropPin(_ point: ExplorePoint) async {
        await session.dropPin(
            point,
            quests: visibleQuests.map(\.exploreSnapshot),
            radiusM: ExploreMatching.searchRadiusM(profileRadiusM: app.profile.radiusM),
            windowMinutes: PersonalLogic.effectiveWindow(
                profileMinutes: app.profile.minutes,
                freeNowMinutes: calendar.freeNowMinutes
            ),
            stepFree: app.profile.stepFree
        )
    }

    private func useLocation() async {
        await session.useMyLocation(
            quests: visibleQuests.map(\.exploreSnapshot),
            radiusM: ExploreMatching.searchRadiusM(profileRadiusM: app.profile.radiusM),
            windowMinutes: PersonalLogic.effectiveWindow(
                profileMinutes: app.profile.minutes,
                freeNowMinutes: calendar.freeNowMinutes
            ),
            stepFree: app.profile.stepFree
        )
    }

    private func rematchVisible() {
        session.rematch(
            quests: visibleQuests.map(\.exploreSnapshot),
            radiusM: ExploreMatching.searchRadiusM(profileRadiusM: app.profile.radiusM),
            windowMinutes: PersonalLogic.effectiveWindow(
                profileMinutes: app.profile.minutes,
                freeNowMinutes: calendar.freeNowMinutes
            ),
            stepFree: app.profile.stepFree
        )
    }

    private func updateCamera(for origin: ExploreOrigin?) {
        guard let origin else {
            camera = .automatic
            return
        }
        camera = .region(
            MKCoordinateRegion(
                center: origin.point.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
            )
        )
    }
}
