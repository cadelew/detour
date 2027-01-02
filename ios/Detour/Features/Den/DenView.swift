import SwiftUI

struct DenView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openTab) private var openTab

    let crewId: String
    var onAccessRevoked: () -> Void

    @State private var den: Den?
    @State private var members: [Member] = []
    @State private var errorMessage: String?
    @State private var openLore: Lore?
    @State private var showAll = false
    @State private var openAfterList: Lore?
    @State private var stage = DenStage()
    @State private var photos = DenPhotoCache()
    @State private var images: [String: UIImage] = [:]
    @State private var onScreen = false
    @State private var landing: CrewLanding?
    private let partyStore = KitchenPartyStore()

    private var covered: Bool { openLore != nil || showAll || landing != nil || scenePhase != .active }

    var body: some View {
        ZStack {
            DenPalette.sky.ignoresSafeArea()
            if let den {
                GeometryReader { proxy in
                    DenRoomView(
                        stage: stage, images: images, topInset: proxy.safeAreaInsets.top,
                        paused: covered || !onScreen, calm: reduceMotion
                    )
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
                VStack(spacing: 10) {
                    if let errorMessage { banner(errorMessage) }
                    Spacer()
                    hint(den)
                }
                .padding(16)
            } else if let errorMessage {
                banner(errorMessage).padding(16)
            } else {
                ProgressView("Opening the den").font(DenPalette.body()).tint(DenPalette.ink)
            }
        }
        .foregroundStyle(DenPalette.ink)
        .navigationTitle(den?.name ?? "The den")
        .navigationBarTitleDisplayMode(.inline)
        // The tab's own page hides its bar, and the den is pushed straight from it.
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        // Only while the den is the page on top, so the crew page keeps the tab bar.
        .preference(key: HidesDetourTabBar.self, value: onScreen)
        .toolbar {
            if let den, !den.lore.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("All the lore", systemImage: "square.grid.2x2.fill") { showAll = true }
                        .tint(DenPalette.ink)
                        .accessibilityIdentifier("all-lore")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: CrewRoute.hub(crewId)) {
                    Label("Crew", systemImage: "person.2")
                }
                .tint(DenPalette.ink)
                .accessibilityLabel("Crew")
                .accessibilityIdentifier("den-crew")
            }
        }
        // Also runs again on the way back from the crew page, which picks up its changes.
        .task(id: "\(app.userId)-\(app.revision)") {
            await load()
            await discoverAliens()
        }
        .task(id: den?.lore.map(\.id)) { await loadImages() }
        .onDisappear { onScreen = false }
        .onAppear {
            onScreen = true
            stage.calm = reduceMotion
            stage.onOpen = { openLore = $0 }
            stage.sound.prepare()
        }
        .onChange(of: reduceMotion) { _, calm in stage.calm = calm }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await load() } }
        }
        .fullScreenCover(item: $landing) { landing in
            AlienDiscoveryView(strangers: landing.strangers, companion: app.companion, onMeet: app.meetAliens) { self.landing = nil }
        }
        .sheet(item: $openLore) { lore in
            LoreDetailView(
                lore: lore,
                author: members.first { $0.id == lore.userId },
                photos: photos,
                onChange: { show($0) },
                onBlocked: {
                    openLore = nil
                    app.invalidate()
                    onAccessRevoked()
                }
            )
        }
        .sheet(isPresented: $showAll, onDismiss: {
            openLore = openAfterList
            openAfterList = nil
        }) {
            if let den {
                AllLoreView(den: den, userId: app.userId, photos: photos) {
                    openAfterList = $0
                    showAll = false
                }
            }
        }
        .accessibilityIdentifier("den-root")
    }

    @ViewBuilder
    private func hint(_ den: Den) -> some View {
        if den.lore.isEmpty {
            HStack(spacing: 12) {
                AlienView(companion: app.companion).frame(width: 64)
                VStack(alignment: .leading, spacing: 8) {
                    Text("These walls are embarrassing").font(DenPalette.title(.title3))
                    Button("Find a quest") { openTab(.explore) }
                        .buttonStyle(CartoonButtonStyle())
                }
            }
            .cartoonCard(.white)
        } else if members.count == 1, DenLayout(den: den, members: [app.userId], userId: app.userId, hung: store.hung).hand.isEmpty {
            NavigationLink("Invite a friend", value: CrewRoute.hub(crewId))
                .buttonStyle(CartoonButtonStyle())
                .accessibilityIdentifier("den-invite")
        }
    }

    private func banner(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(DenPalette.body())
            Button("Try again") { Task { await load() } }
                .buttonStyle(CartoonButtonStyle())
        }
        .cartoonCard(.white)
    }

    private var store: DenRoomStore { DenRoomStore(userId: app.userId, crewId: crewId) }

    /// Introduces anyone whose alien you haven't met, once this screen has settled.
    @MainActor
    private func discoverAliens() async {
        try? await Task.sleep(for: .seconds(0.6))
        guard !Task.isCancelled, onScreen, landing == nil else { return }
        guard openLore == nil, !showAll, openAfterList == nil else { return }
        let strangers = app.strangers(in: members)
        if !strangers.isEmpty { landing = CrewLanding(strangers: strangers) }
    }

    @MainActor
    private func load() async {
        do {
            async let crew = CrewAPI.get(api: app.api, id: crewId)
            async let latest = DenAPI.den(api: app.api, crewId: crewId)
            let (loadedCrew, loadedDen) = try await (crew, latest)
            members = loadedCrew.members
            errorMessage = nil
            show(loadedDen)
        } catch {
            guard !Task.isCancelled else { return }
            let failure = CrewFailure.from(error)
            if failure.accessRevoked {
                onAccessRevoked()
            } else {
                errorMessage = failure.message
            }
        }
    }

    private func show(_ latest: Den) {
        // The room fades in the first time.
        withAnimation(den == nil ? .easeOut(duration: 0.3) : nil) { den = latest }
        let userId = app.userId
        stage.onKitchenParty = { partyStore.markSeen(latest, userId: userId) }
        stage.update(
            den: latest, members: members, userId: userId,
            celebrate: partyStore.shouldCelebrate(latest, userId: userId), store: store,
            companion: app.companion
        )
    }

    @MainActor
    private func loadImages() async {
        // The wall, your hand and everyone's raised arms fit well inside the newest twenty.
        for lore in den?.lore.prefix(20) ?? [] where images[lore.id] == nil {
            guard !Task.isCancelled else { return }
            guard let full = try? await photos.image(for: lore.id, api: app.api) else { continue }
            images[lore.id] = await full.byPreparingThumbnail(ofSize: Self.thumbnail(for: full.size)) ?? full
        }
    }

    /// Small enough to redraw every frame, and still sharp at the size photos hang.
    private static func thumbnail(for size: CGSize) -> CGSize {
        let scale = min(1, 320 / max(1, min(size.width, size.height)))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}

/// Fits the stage to the phone, runs it, and passes touches in.
private struct DenRoomView: View {
    let stage: DenStage
    let images: [String: UIImage]
    let topInset: CGFloat
    let paused: Bool
    let calm: Bool

    @GestureState private var touching = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = min(size.width / DenStage.size.width, size.height / DenStage.size.height)
            let origin = CGPoint(x: (size.width - DenStage.size.width * scale) / 2, y: size.height - DenStage.size.height * scale)
            let barY = (topInset + 20 - origin.y) / scale
            let toStage = { (point: CGPoint) in CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale) }
            TimelineView(.animation(minimumInterval: calm ? 1.0 / 15 : 1.0 / 60, paused: paused)) { timeline in
                Canvas { context, _ in
                    stage.barY = barY
                    stage.advance(to: timeline.date)
                    context.translateBy(x: origin.x, y: origin.y)
                    context.scaleBy(x: scale, y: scale)
                    let bounds = CGRect(x: -origin.x / scale, y: -origin.y / scale, width: size.width / scale, height: size.height / scale)
                    stage.draw(in: context, bounds: bounds) { images[$0] }
                    if let shown = stage.shownDen {
                        let line = stage.handIsEmpty ? DenLogic.goalLine(shown) : "Throw your photo at the wall"
                        context.draw(
                            Text(line).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(DenPalette.ink),
                            at: CGPoint(x: 195, y: barY + 27)
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { value, active, _ in
                        if !active { active = true }
                    }
                    .onChanged { value in
                        if value.translation == .zero { stage.touchBegan(at: toStage(value.startLocation)) }
                        stage.touchMoved(to: toStage(value.location))
                    }
                    .onEnded { value in
                        stage.touchEnded(
                            at: toStage(value.location),
                            velocity: CGPoint(x: value.velocity.width / scale, y: value.velocity.height / scale)
                        )
                    }
            )
            // The system can take a touch away without ending the gesture.
            .onChange(of: touching) { _, active in
                if !active { DispatchQueue.main.async { stage.touchEnded(at: .zero, velocity: .zero, cancelled: true) } }
            }
            .accessibilityElement(children: .contain)
            .accessibilityChildren { accessibleRoom }
        }
    }

    private var accessibleRoom: some View {
        VStack {
            if let den = stage.den {
                Text(DenLogic.goalLine(den))
                    .accessibilityLabel("Den energy, \(den.energy) of \(den.goal). \(DenLogic.goalLine(den))")
            }
            ForEach(stage.photos, id: \.lore.id) { photo in
                Button(label(photo)) { stage.activate(photo) }
            }
            ForEach(stage.actors, id: \.id) { actor in
                Button("Poke \(actor.handle)") { stage.poke(actor) }
            }
        }
    }

    private func label(_ photo: DenStage.Photo) -> String {
        switch photo.place {
        case .hand: "Hang your photo: \(photo.lore.caption)"
        case .held: "\(photo.lore.handle) wants your vote: \(photo.lore.caption)"
        default: "\(photo.lore.handle), \(photo.lore.canon ? "canon" : "not canon yet"): \(photo.lore.caption)"
        }
    }
}

/// Every photo in the den, including the ones that no longer fit on the wall.
private struct AllLoreView: View {
    let den: Den
    let userId: String
    let photos: DenPhotoCache
    var onOpen: (Lore) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(den.lore) { lore in
                        Button { onOpen(lore) } label: { LoreRow(lore: lore, photos: photos) }
                            .buttonStyle(SquishButtonStyle())
                    }
                }
                .padding(16)
            }
            .foregroundStyle(DenPalette.ink)
            .background(DenPalette.sky.ignoresSafeArea())
            .navigationTitle("The lore so far")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.tint(DenPalette.ink) }
            }
        }
    }
}

private struct LoreRow: View {
    let lore: Lore
    let photos: DenPhotoCache

    var body: some View {
        HStack(spacing: 12) {
            LorePhotoView(loreId: lore.id, photos: photos)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(lore.caption).font(DenPalette.title(.headline))
                Text("\(lore.handle) · \(lore.canon ? "Canon" : "Waiting on votes")").font(DenPalette.body(.subheadline))
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .cartoonCard(.white)
        .accessibilityElement(children: .combine)
    }
}
