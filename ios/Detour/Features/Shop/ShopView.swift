import SwiftUI

/// The dress-up room: try things on your alien, by tapping or dragging, then buy the whole look.
/// The room stays put while the tray scrolls under it.
struct ShopView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openTab) private var openTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showPaywall = false
    /// The look being tried on. Nil shows what it's wearing.
    @State private var trying: ShopLook?
    @State private var slot = ShopSlot.coat
    @State private var loaded = false
    @State private var busy = false
    @State private var message: String?
    @State private var pops = 0
    @State private var hops = 0
    @State private var bursts = 0
    @State private var freezePops = 0
    @State private var misses = 0
    @State private var cheering = false
    @State private var drag: ShopDrag?
    @State private var drags = 0
    @State private var overStage = false
    /// Keeps the release that ends a lift from also counting as a tap.
    @State private var lifted = false
    @State private var frames = ShopFrames()

    private static let space = "shop"
    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    private var wallet: Wallet? { app.stats.wallet }
    private var worn: ShopLook {
        ShopLook(coat: app.companion?.coat ?? .original, outfit: app.companion?.outfit ?? Outfit.none)
    }
    private var look: ShopLook { trying ?? worn }
    private var rules: ShopRules? {
        guard app.companion != nil, let wallet else { return nil }
        return ShopRules(wallet: wallet, worn: worn)
    }
    /// The picked slot, unless an older server has taken it away.
    private var shownSlot: ShopSlot { rules?.slots.contains(slot) == false ? .coat : slot }

    var body: some View {
        GeometryReader { geo in
            // A 4.7-inch screen gets a shorter room and the title in the top bar.
            let compact = geo.size.height < 640
            let stageHeight = compact ? 180 : min(300, geo.size.height * 0.37)
            VStack(spacing: 0) {
                if typeSize.isAccessibilitySize {
                    // Large text needs the whole screen to scroll.
                    ScrollView {
                        VStack(spacing: 0) {
                            header(compact: compact, stageHeight: stageHeight)
                            tray
                            actionBar
                        }
                    }
                    .scrollDisabled(drag != nil)
                    .refreshable { await load() }
                } else {
                    header(compact: compact, stageHeight: stageHeight)
                    // A new slot starts at its top.
                    ScrollView { tray }
                        .id(shownSlot)
                        .scrollDisabled(drag != nil)
                        .refreshable { await load() }
                    actionBar
                }
            }
        }
        .overlay { floating }
        .coordinateSpace(name: Self.space)
        .readFrame(in: .global) { frames.origin = $0.origin }
        .journalScreen()
        .task(id: app.userId) { await load() }
        .onAppear { Task { await load() } }
        .onDisappear {
            trying = nil
            drag = nil
            cheering = false
        }
        .onChange(of: app.userId) {
            trying = nil
            drag = nil
            message = nil
            loaded = false
        }
        .task(id: bursts) {
            guard bursts > 0 else { return }
            cheering = true
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { cheering = false }
        }
        .fullScreenCover(isPresented: $showPaywall) {
            DetourPaywall()
        }
    }

    // MARK: Room

    private func header(compact: Bool, stageHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if compact {
                TopBar { title(.title3) }
            } else {
                TopBar()
                title(.largeTitle)
            }
            stage(height: stageHeight)
            if let rules {
                slotPicker(rules.slots)
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private func title(_ style: Font.TextStyle) -> some View {
        Text("Shop")
            .font(Theme.title(style))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func stage(height: CGFloat) -> some View {
        var dressed = app.companion
        dressed?.coat = look.coat
        dressed?.outfit = look.outfit
        return AlienHomeRoom(
            companion: dressed,
            stage: GrowthStage.at(xp: wallet?.xp ?? 0),
            height: height,
            cheering: cheering || (drag != nil && drag?.returning == false),
            pop: pops,
            outfitReaction: hops
        )
        .overlay {
            if drag != nil && drag?.returning == false {
                RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous)
                    .strokeBorder(overStage ? Theme.lime : Theme.plum,
                                  style: StrokeStyle(lineWidth: overStage ? 7 : 3, dash: overStage ? [] : [10, 8]))
                    .allowsHitTesting(false)
            }
        }
        .overlay { ConfettiBurst(trigger: bursts) }
        .overlay(alignment: .topTrailing) {
            CircleIconButton(systemName: "shuffle", label: "Try a random look", action: shuffle)
                .disabled(busy || rules == nil)
                .accessibilityIdentifier("shop-shuffle")
                .padding(10)
        }
        .readFrame(in: .named(Self.space)) { frames.stage = $0 }
    }

    private func slotPicker(_ slots: [ShopSlot]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(slots, id: \.self) { choice in
                    ChipButton(title: choice.title, selected: shownSlot == choice) {
                        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { slot = choice }
                    }
                    .accessibilityIdentifier("shop-slot-\(choice.rawValue)")
                }
            }
        }
    }

    // MARK: Tray and cards

    private var tray: some View {
        VStack(alignment: .leading, spacing: 20) {
            Group {
                // Stacked, so the old slot and the new one cross over instead of pushing each other.
                ZStack(alignment: .top) {
                    if let rules, let alien = app.companion?.alien {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(ShopItem.all(in: shownSlot), id: \.self) { item in
                                tile(item, alien: alien, rules: rules)
                            }
                        }
                        .id(shownSlot)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: 40)))
                    } else if loaded && wallet == nil {
                        StatusPanel(title: "Can't load the shop", message: "Check your connection.") {
                            loaded = false
                            Task { await load() }
                        }
                    } else {
                        SkeletonRows(count: 2, height: 112)
                    }
                }
            }

            if PaywallStore.isOpen {
                ShopProCard(userID: app.userId) { showPaywall = true }
            }

            if let streak = app.stats.streak {
                VStack(alignment: .leading, spacing: 10) {
                    heading("Streak")
                    ShopFreezeCard(streak: streak, coins: wallet?.coins ?? 0, busy: busy, pops: freezePops) {
                        purchase { try await buyFreeze() }
                    }
                }
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 4)
        .padding(.bottom, Theme.margin)
        .background { ShopLift(enabled: !busy && rules != nil, began: pickUp, moved: carry, ended: drop) }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(Theme.title(.title2))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func tile(_ item: ShopItem, alien: Alien, rules: ShopRules) -> some View {
        ShopTile(item: item, alien: alien, worn: rules.worn.has(item), on: look.has(item),
                 price: rules.owns(item) ? nil : rules.price(item)) {
            tap(item)
        }
        .disabled(busy)
        .opacity(drag?.item == item ? 0.4 : 1)
        .readFrame(in: .named(Self.space)) { frames.tiles[item] = $0 }
    }

    // MARK: The button

    @ViewBuilder
    private var actionBar: some View {
        if let rules {
            VStack(spacing: 8) {
                if let message {
                    ErrorText(message: message)
                }
                if case .save(let total, let coins) = rules.action(for: look) {
                    savings(coins: coins, price: total)
                }
                HStack(spacing: 10) {
                    if look != worn {
                        CircleIconButton(systemName: "arrow.uturn.backward", label: "Undo try-on", action: undo)
                            .disabled(busy)
                            .accessibilityIdentifier("shop-undo")
                    }
                    action(rules.action(for: look))
                        .shake(trigger: misses)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func action(_ action: ShopAction) -> some View {
        switch action {
        case .wearing:
            disabledButton("Wearing")
        case .unavailable:
            disabledButton("Not for sale")
        case .wear:
            Button("Wear it", action: wear)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(busy)
                .accessibilityIdentifier("shop-action")
        case .buy(let items, let total):
            Button {
                let chosen = look
                purchase { try await buy(chosen, items: items) }
            } label: {
                HStack(spacing: 10) {
                    Text("Buy")
                    CoinLabel(amount: total)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            .accessibilityIdentifier("shop-action")
        case .save:
            Button("Find a quest") { openTab(.explore) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("shop-action")
        }
    }

    private func disabledButton(_ title: String) -> some View {
        Button(title) {}
            .buttonStyle(PrimaryButtonStyle(enabled: false))
            .disabled(true)
            .accessibilityIdentifier("shop-action")
    }

    private func savings(coins: Int, price: Int) -> some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(.white)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.plum)
                            .frame(width: max(12, geo.size.width * min(1, Double(coins) / Double(max(price, 1)))))
                    }
                }
                .frame(height: 12)
            CoinLabel(amount: price, prefix: "\(coins) / ")
                .font(Theme.body(.subheadline).weight(.bold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(coins) of \(price) coins")
    }

    // MARK: Trying on

    /// Shows `next` on the alien. The real outfit doesn't change.
    private func show(_ next: ShopLook) {
        trying = next == worn ? nil : next
        message = nil
    }

    private func tap(_ item: ShopItem) {
        guard !busy, !lifted else { return }
        let next = look.tapping(item, worn: worn)
        guard next != look else { return }
        let putOn = next.has(item)
        show(next)
        if case .coat = item { pops += 1 } else { hops += 1 }
        Haptics.tick()
        if putOn { GameSound.shared.equip() }
    }

    private func undo() {
        trying = nil
        message = nil
        pops += 1
    }

    private func shuffle() {
        guard !busy, let rules else { return }
        var random = SystemRandomNumberGenerator()
        show(rules.shuffle(from: look, using: &random))
        hops += 1
        Haptics.tick()
        GameSound.shared.equip()
    }

    private func wear() {
        app.dress(coat: look.coat, outfit: look.outfit)
        trying = nil
        message = nil
        hops += 1
        Haptics.success()
        GameSound.shared.equip()
    }

    // MARK: Dragging

    /// Follows the finger. Dragging never buys.
    private func carry(to point: CGPoint) {
        guard drag?.returning == false else { return }
        drag?.finger = frames.local(point)
        let over = isOverStage
        if over != overStage {
            overStage = over
            if over { Haptics.tick() }
        }
    }

    private var isOverStage: Bool {
        guard let drag else { return false }
        return frames.stage.contains(drag.finger) || frames.stage.contains(drag.center)
    }

    /// Press and hold lifts the tile under the finger.
    private func pickUp(at point: CGPoint) -> Bool {
        let finger = frames.local(point)
        guard !busy, let item = ShopItem.all(in: shownSlot).first(where: { frames.tiles[$0]?.contains(finger) == true }),
              let tile = frames.tiles[item] else { return false }
        let origin = CGPoint(x: tile.midX, y: tile.midY)
        drags += 1
        lifted = true
        overStage = false
        // Starts on the tile, then rises above the finger once it moves.
        drag = ShopDrag(item: item, origin: origin, finger: CGPoint(x: origin.x, y: origin.y + 44), serial: drags)
        Haptics.press()
        return true
    }

    /// Snaps on over the room, otherwise springs back to its tile.
    private func drop(cancelled: Bool) {
        // The tile's own tap fires around this same release, so lower the flag just after.
        Task {
            try? await Task.sleep(for: .seconds(0.1))
            lifted = false
        }
        guard let held = drag, !held.returning else { return }
        overStage = false
        if !cancelled, !busy, rules != nil, frames.stage.contains(held.finger) || frames.stage.contains(held.center) {
            drag = nil
            show(look.wearing(held.item))
            hops += 1
            Haptics.success()
            GameSound.shared.equip()
        } else if reduceMotion {
            drag = nil
        } else {
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) {
                drag?.returning = true
            } completion: {
                if drag?.serial == held.serial { drag = nil }
            }
        }
    }

    /// The lifted item, above everything.
    @ViewBuilder
    private var floating: some View {
        if let drag, let alien = app.companion?.alien {
            ShopItemArt(item: drag.item, alien: alien)
                .frame(width: 88, height: 88)
                .scaleEffect(drag.returning || reduceMotion ? 1 : 1.2)
                .position(drag.center)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Server

    private func load() async {
        let user = app.userId
        await app.stats.refresh(app.api)
        guard !Task.isCancelled, app.userId == user else { return }
        loaded = true
    }

    /// One purchase at a time. An answer for an account that has since signed out is ignored.
    private func purchase(_ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        message = nil
        let user = app.userId
        Task {
            defer { busy = false }
            do {
                try await work()
            } catch {
                guard app.userId == user else { return }
                message = PersonalFailure.message(for: error)
                misses += 1
                Haptics.failure()
            }
        }
    }

    /// Buys the unowned pieces and puts the whole look on.
    private func buy(_ chosen: ShopLook, items: [String]) async throws {
        let user = app.userId
        if wallet?.itemPrices.isEmpty == true {
            // A server without clothes has only the coat endpoint.
            try await app.stats.buy(chosen.coat, api: app.api)
        } else {
            try await app.stats.buy(items: items, api: app.api)
        }
        guard app.userId == user else { return }
        GameSound.shared.coin()
        app.dress(coat: chosen.coat, outfit: chosen.outfit)
        trying = nil
        // Lets the coins roll down before the cheering.
        try? await Task.sleep(for: .seconds(0.4))
        guard app.userId == user else { return }
        hops += 1
        bursts += 1
        Haptics.success()
        GameSound.shared.fanfare()
    }

    private func buyFreeze() async throws {
        let user = app.userId
        try await app.stats.buyFreeze(api: app.api)
        guard app.userId == user else { return }
        freezePops += 1
        Haptics.success()
        GameSound.shared.coin()
    }
}
