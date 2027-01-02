import SwiftUI

/// The Friends tab: your crews' ships parked in a clearing where your friends hang out.
struct CrewDirectoryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.tabBarHeight) private var tabBarHeight
    @Binding var path: [CrewRoute]

    @State private var crews: [Crew] = []
    @State private var limits: CrewLimits?
    @State private var friends = FriendsResponse()
    @State private var friendsLoaded = false
    /// Who was a friend at the last load, so a new one can walk in. Nil until the list first arrives.
    @State private var knownFriends: Set<String>?
    /// Last week's most adventurous.
    @State private var champions: Set<String> = []
    @State private var isLoading = true
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    @State private var staleMessage: String?
    @State private var actionMessage: String?
    @State private var loadCount = 0

    @State private var showCreate = false
    @State private var showJoin = false
    @State private var showFind = false
    @State private var invite: CreatedInvite?
    @State private var isInviting = false

    @State private var stage = ClearingStage()
    @State private var revision = 0
    @State private var onScreen = false
    /// The iris is closing over the screen, on the way into a den.
    @State private var covering = false
    @State private var drawerOpen = false
    @State private var drawerDrag: CGFloat = 0
    @State private var padOpen = false
    @State private var cardID: String?
    @State private var profile: Person?
    /// What a button on the profile asked for, once the sheet is out of the way.
    @State private var afterProfile: (() -> Void)?
    /// The tab bar's last height, so nothing jumps while it is put away.
    @State private var barHeight: CGFloat = 0

    private var paused: Bool {
        !onScreen || !path.isEmpty || drawerOpen || showCreate || showJoin || showFind || invite != nil || profile != nil || scenePhase != .active
    }

    private var motion: Animation? { reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25) }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let insets = proxy.safeAreaInsets
                let bar = tabBarHeight > 0 ? tabBarHeight : barHeight
                let size = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                                  height: proxy.size.height + insets.top + insets.bottom)
                let layout = ClearingLayout(size: size, safeTop: insets.top, tabTop: size.height - insets.bottom - bar)
                ZStack(alignment: .top) {
                    ClearingView(
                        stage: stage, layout: layout, ships: stage.ships, revision: revision,
                        paused: paused, calm: reduceMotion,
                        onShip: board, onPad: tapPad, onFriend: showCard, onGround: closeCards
                    )
                    .ignoresSafeArea()
                    .accessibilityHidden(drawerOpen)

                    chrome
                        .opacity(covering ? 0 : 1)
                        .allowsHitTesting(!covering)
                        .accessibilityHidden(drawerOpen || covering)

                    cards
                        .padding(.horizontal, 12)
                        .padding(.bottom, bar + 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .accessibilityHidden(drawerOpen)
                }
            }
            // The keyboard must not squash the clearing, but the drawer's search has to stay above it.
            .ignoresSafeArea(.keyboard)

            GeometryReader { proxy in
                drawer(width: min(286, proxy.size.width - 74))
            }
        }
        .accessibilityElement(children: .contain)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        // The drawer covers the tab bar, and so does the iris.
        .preference(key: HidesDetourTabBar.self, value: drawerOpen || covering)
        .onChange(of: tabBarHeight, initial: true) { _, height in
            if height > 0 { barHeight = height }
        }
        .onAppear(perform: appear)
        .onDisappear(perform: disappear)
        .onChange(of: path.isEmpty) { _, empty in
            if empty { comeOut() }
        }
        .onChange(of: reduceMotion) { _, calm in
            stage.calm = calm
            revision += 1
        }
        .onChange(of: app.companion) { _, _ in apply() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, onScreen { Task { await load() } }
        }
        .task(id: "\(app.userId)-\(app.revision)") { await load() }
        .task(id: "\(app.userId)-\(app.revision)") {
            // Only for the ribbons, so a failure just leaves them as they were.
            if let race = try? await AdventurousAPI.load(app.api) { champions = Set(race.champions) }
        }
        .sheet(isPresented: $showCreate) {
            CrewCreateSheet { crew in
                showCreate = false
                app.invalidate()
                path.append(.den(crew.id))
            }
        }
        .sheet(isPresented: $showJoin) {
            CrewJoinSheet { crew in
                showJoin = false
                app.invalidate()
                path.append(.den(crew.id))
            }
        }
        .sheet(isPresented: $showFind) {
            FindFriendsView(friends: friends) { app.invalidate() }
        }
        .sheet(item: $profile, onDismiss: {
            let next = afterProfile
            afterProfile = nil
            next?()
        }) { person in
            FriendProfileView(
                person: person, crews: crews, champion: champions.contains(person.id),
                onRoute: { route in leaveProfile { path.append(route) } },
                onInvite: { leaveProfile(then: inviteFriend) },
                onChange: { app.invalidate() }
            )
            .environment(\.wall, Theme.lavender)
        }
        .sheet(item: $invite) { created in
            CrewInviteTokenSheet(invite: created) { invite = nil }
        }
    }

    // MARK: Title and banners

    private var chrome: some View {
        VStack(alignment: .leading, spacing: 10) {
            TopBar { friendsButton }
            if isLoading && !hasLoaded {
                ProgressView()
                    .frame(width: 44, height: 44)
                    .background(.white, in: Circle())
                    .accessibilityLabel("Loading friends")
            }
            if let message = errorMessage ?? staleMessage {
                CrewBanner(text: message) { Task { await load() } }
            }
            if let actionMessage {
                CrewBanner(text: actionMessage)
                    .onTapGesture { self.actionMessage = nil }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var friendsButton: some View {
        Button {
            guard stage.phase == .out || stage.phase == .returning else { return }
            closeCards()
            drawerOpen = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.2")
                Text("\(friends.people.count)")
            }
            .font(.system(.body, design: .rounded).weight(.black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 13)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .background(.white, in: Capsule())
            .overlay(alignment: .topTrailing) {
                if !friends.incoming.isEmpty {
                    Circle()
                        .fill(Theme.berry)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                }
            }
        }
        .buttonStyle(SquishButtonStyle())
        .animation(motion, value: drawerOpen)
        .accessibilityLabel("All friends, \(friends.people.count)" + (friends.incoming.isEmpty ? "" : ", friend requests waiting"))
        .accessibilityIdentifier("friends-open")
    }

    // MARK: Cards

    private var cardPerson: Person? { cardID.flatMap(person) }

    private func person(_ id: String) -> Person? {
        (friends.people + friends.incoming + friends.outgoing).first { $0.id == id }
    }

    private var cards: some View {
        VStack(spacing: 0) {
            if let person = cardPerson {
                FriendCard(
                    person: person, crews: crews, champion: champions.contains(person.id),
                    onProfile: { profile = person },
                    onRoute: { route in
                        cardID = nil
                        path.append(route)
                    },
                    onInvite: inviteFriend,
                    onChange: { app.invalidate() },
                    onClose: { cardID = nil }
                )
                .id(person.id)
                .transition(slideUp)
            } else if padOpen {
                CrewAddButtons(
                    limits: limits,
                    onCreate: {
                        padOpen = false
                        showCreate = true
                    },
                    onJoin: {
                        padOpen = false
                        showJoin = true
                    }
                )
                .padding(16)
                .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .accessibilityAction(.escape) { padOpen = false }
                .transition(slideUp)
            }
        }
        .animation(motion, value: cardID)
        .animation(motion, value: padOpen)
    }

    private var slideUp: AnyTransition {
        reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity)
    }

    // MARK: Drawer

    private func drawer(width: CGFloat) -> some View {
        ZStack(alignment: .trailing) {
            if drawerOpen {
                Theme.ink.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { drawerOpen = false }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                FriendsDrawer(
                    friends: friends,
                    onPick: pick,
                    onFind: {
                        drawerOpen = false
                        showFind = true
                    },
                    onChange: { app.invalidate() },
                    onClose: { drawerOpen = false }
                )
                .frame(width: width)
                .frame(maxHeight: .infinity)
                .offset(x: drawerDrag)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 20)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            drawerDrag = max(0, value.translation.width)
                        }
                        .onEnded { value in
                            if drawerDrag > 0, drawerDrag > 80 || value.predictedEndTranslation.width > 160 { drawerOpen = false }
                            withAnimation(motion) { drawerDrag = 0 }
                        }
                )
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { drawerOpen = false }
                .transition(reduceMotion ? .identity : .move(edge: .trailing))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .animation(motion, value: drawerOpen)
    }

    // MARK: Actions

    private func tapPad() {
        guard stage.phase == .out || stage.phase == .returning else { return }
        cardID = nil
        padOpen.toggle()
    }

    private func closeCards() {
        cardID = nil
        padOpen = false
    }

    private func showCard(_ id: String) {
        guard person(id) != nil else { return }
        padOpen = false
        cardID = id
        stage.present(id)
        revision += 1
    }

    private func leaveProfile(then next: @escaping () -> Void) {
        afterProfile = {
            drawerOpen = false
            cardID = nil
            next()
        }
        profile = nil
    }

    /// Picked from the drawer: their profile, or a walk into view with their card up if you aren't friends yet.
    private func pick(_ person: Person) {
        if person.hasProfile {
            profile = person
            return
        }
        drawerOpen = false
        padOpen = false
        cardID = person.id
        stage.summon(resident(person))
        revision += 1
    }

    private func board(_ crewId: String) {
        closeCards()
        actionMessage = nil
        stage.board(crewId)
        revision += 1
    }

    private func open(_ crewId: String) {
        guard onScreen, path.isEmpty else { return comeOut() }
        var now = Transaction()
        now.disablesAnimations = true
        withTransaction(now) { path.append(.den(crewId)) }
        Task {
            // If the den never covered us, don't leave the screen stuck behind the iris.
            try? await Task.sleep(for: .seconds(1))
            if onScreen { comeOut() }
        }
    }

    private func comeOut() {
        stage.comeOut()
        covering = false
        revision += 1
    }

    private func appear() {
        onScreen = true
        stage.calm = reduceMotion
        stage.onIris = { DispatchQueue.main.async { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { covering = stage.phase != .out && stage.phase != .returning } } }
        stage.onEntered = { crewId in DispatchQueue.main.async { open(crewId) } }
        if path.isEmpty { comeOut() }
    }

    private func disappear() {
        // Cards stay as they were: a paywall opened from one lives inside it.
        onScreen = false
        // Leaving for another tab with the drawer open mustn't keep the tab bar away.
        drawerOpen = false
        // A swipe the system took away mustn't leave the ships between pages.
        stage.endPageDrag(throwDistance: 0)
        // Pushed into a den, the crew is ready to climb out for the way back. Anywhere else, call it off.
        if path.isEmpty { stage.cancelBoarding() } else { stage.comeOut() }
        covering = false
        revision += 1
    }

    /// An invite to a crew you host, or the pad when you don't have one yet.
    private func inviteFriend() {
        cardID = nil
        let owned = crews.filter { CrewLogic.isOwner($0, userId: app.userId) }
        guard let crew = owned.first(where: { $0.members.count < $0.maxMembers }) ?? owned.first else {
            padOpen = true
            return
        }
        guard !isInviting else { return }
        isInviting = true
        actionMessage = nil
        Task {
            defer { isInviting = false }
            do {
                invite = try await CrewAPI.createInvite(api: app.api, crewId: crew.id)
                Haptics.success()
                app.invalidate()
            } catch {
                actionMessage = CrewFailure.from(error).message
            }
        }
    }

    // MARK: Data

    @MainActor
    private func load() async {
        loadCount += 1
        let mine = loadCount
        if !hasLoaded { isLoading = true }
        errorMessage = nil
        async let crewList = CrewAPI.list(api: app.api)
        async let friendList = FriendsAPI.list(api: app.api)
        do {
            let response = try await crewList
            var latest: FriendsResponse?
            var missed: CrewFailure?
            do { latest = try await friendList } catch { missed = CrewFailure.from(error) }
            guard mine == loadCount, !Task.isCancelled else { return }
            crews = response.crews
            limits = response.limits
            if let latest {
                friends = latest
                friendsLoaded = true
            } else if !friendsLoaded {
                friends = FriendsResponse(people: Self.crewmates(in: response.crews, userId: app.userId))
            }
            staleMessage = missed.map { "Couldn't refresh friends. \($0.message)" }
            hasLoaded = true
            isLoading = false
            apply()
        } catch {
            guard mine == loadCount, !Task.isCancelled else { return }
            let message = CrewFailure.from(error).message
            isLoading = false
            if hasLoaded {
                staleMessage = "Couldn't refresh. \(message)"
            } else {
                errorMessage = message
            }
        }
    }

    private func resident(_ person: Person) -> ClearingStage.Resident {
        ClearingStage.Resident(id: person.id, name: person.handle, companion: person.alien)
    }

    /// Puts the latest data in the clearing.
    private func apply() {
        guard hasLoaded else { return }
        if let cardID, person(cardID) == nil { self.cardID = nil }
        var people = friends.people
        // Someone you just called over from your requests stays while their card is up.
        if let card = cardPerson, !people.contains(where: { $0.id == card.id }) { people.append(card) }
        welcomeNewFriends()
        let now = Date()
        let name = app.companion?.trimmedName ?? ""
        stage.update(
            me: ClearingStage.Resident(id: app.userId, name: name.isEmpty ? "You" : name, companion: app.companion),
            friends: people.map(resident),
            ships: crews.map { crew in
                ClearingStage.Ship(
                    id: crew.id, name: crew.name,
                    lights: !CrewLogic.openPolls(in: crew, now: now).isEmpty,
                    flag: !CrewLogic.upcomingPlans(in: crew, now: now).isEmpty,
                    members: crew.members.map(\.id)
                )
            }
        )
        revision += 1
    }

    /// A friendship made since the last load walks into the clearing instead of popping in.
    private func welcomeNewFriends() {
        guard friendsLoaded else { return }
        let current = Set(friends.people.filter { $0.relation == .friend }.map(\.id))
        if let knownFriends, !reduceMotion {
            for person in friends.people where current.contains(person.id) && !knownFriends.contains(person.id) && stage.actor(person.id) == nil {
                stage.summon(resident(person))
            }
        }
        knownFriends = current
    }

    /// Who you share a crew with, for when the friends list can't be loaded.
    static func crewmates(in crews: [Crew], userId: String) -> [Person] {
        var people: [String: Person] = [:]
        for crew in crews {
            for member in crew.members where member.id != userId {
                people[member.id, default: Person(id: member.id, handle: member.handle, alien: member.alien)].crewIds.append(crew.id)
            }
        }
        return people.values.sorted { ($1.crewIds.count, $0.handle) < ($0.crewIds.count, $1.handle) }
    }
}

enum CrewRoute: Hashable {
    case hub(String)
    case den(String)
    case plan(String, String)
    case availability(String)
    case compose(String)
}
