import MapKit
import SwiftUI

struct ExploreView: View {
    /// Place search, location and the map are for the place-bound quests planned for v2.
    private static let showsPlaces = false

    @Environment(AppModel.self) private var app
    @Environment(CalendarAvailability.self) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var session = ExploreSession()
    @State private var catalog: [Quest] = []
    @State private var loadError: String?
    /// False until the first answer, so an empty list isn't shown before there is one.
    @State private var loaded = false
    @State private var category: String?
    @State private var query = ""
    @State private var showWindow = false
    @State private var loadedUserId: String?
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if showWindow {
                    PersonalFilterBar()
                        .transition(.opacity)
                }
                CalendarControlsView()
                if Self.showsPlaces {
                    searchRow
                    locationRow
                }
                categoryChips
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
        VStack(alignment: .leading, spacing: 12) {
            TopBar()
            titleRow
        }
    }

    private var titleRow: some View {
        HStack {
            Text("Quests")
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button(showWindow ? "Done" : "Adjust") {
                setWindow(!showWindow)
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityLabel(showWindow ? "Hide window controls" : "Adjust time and budget")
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
            .font(Theme.body(.subheadline).weight(.semibold))
            .foregroundStyle(Theme.plum)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .accessibilityLabel("Search this place")
        }
        .padding(.horizontal, 12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    private var locationRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button("Use my location") {
                    Task { await useLocation() }
                }
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.plum)
                .frame(minHeight: Theme.target)
                .accessibilityHint("Asks once for location permission and takes a single fix")

                Spacer(minLength: 8)

                Button("Reset place") {
                    session.reset()
                    query = ""
                    camera = .automatic
                }
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.plum)
                .frame(minHeight: Theme.target)
                .disabled(session.origin == nil && query.isEmpty)
                .accessibilityHint("Clears the in-memory place and nearby ideas")

            }

            if let origin = session.origin {
                Text(originCopy(origin))
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.plum)
            } else {
                Text("Search anywhere or tap the map to drop a pin. GPS stays off until you choose Use my location.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if session.locationStatus == .denied {
                Text("Location is off. Manual search and dropped pins still work.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.ink)
            } else if session.locationStatus == .unavailable {
                Text("A location fix is unavailable. Manual search still works.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.ink)
            } else if case .ready(let approximate) = session.locationStatus, approximate {
                Text("Using an approximate location from this device.")
                    .font(Theme.body(.footnote))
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
        if !loaded && catalog.isEmpty && loadError == nil {
            SkeletonRows()
        } else if let loadError, catalog.isEmpty {
            StatusPanel(
                title: "Quests are unavailable",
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

                if Self.showsPlaces {
                    mapBlock
                }

                if session.isSearching {
                    LoadingPanel(label: "Looking up real places nearby")
                } else if let searchMessage = session.searchMessage {
                    Text(searchMessage)
                        .font(Theme.body(.footnote))
                        .foregroundStyle(Theme.inkSoft)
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
                .buttonStyle(SquishButtonStyle())
                .padding(12)
            }
        }
    }

    @ViewBuilder
    private var portableList: some View {
        let visible = visibleQuests
        VStack(alignment: .leading, spacing: 12) {
            if visible.isEmpty {
                // Clearing the category only helps if something is hiding behind it.
                let hidden = category != nil && !PersonalLogic.fitting(
                    catalog,
                    profile: app.profile,
                    freeNowMinutes: calendar.freeNowMinutes
                ).isEmpty
                StatusPanel(
                    title: "Nothing fits this window",
                    retryTitle: hidden ? "Show all categories" : "Adjust window",
                    retry: {
                        if hidden {
                            category = nil
                        } else {
                            setWindow(true)
                        }
                    }
                )
            } else {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, quest in
                    NavigationLink(value: PersonalRoute.quest(quest.id)) {
                        CompactQuestRow(quest: quest)
                    }
                    .buttonStyle(SquishButtonStyle())
                    .entrance(index)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: visible.map(\.id))
    }

    private func setWindow(_ shown: Bool) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { showWindow = shown }
    }

    private var visibleQuests: [Quest] {
        let categorized = PersonalLogic.filter(catalog, category: category)
        return PersonalLogic.fitting(
            categorized,
            profile: app.profile,
            freeNowMinutes: calendar.freeNowMinutes
        )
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
            loaded = false
            loadedUserId = userId
            session.bind(userId: userId)
        }
        do {
            let next = try await PersonalAPI.quests(app.api)
            guard userId == app.userId else { return }
            catalog = next.quests
            loadError = nil
            loaded = true
            rematchVisible()
        } catch {
            guard userId == app.userId else { return }
            loadError = PersonalFailure.message(for: error)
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
