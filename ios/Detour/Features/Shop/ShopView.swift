import SwiftUI

/// Try an outfit on your alien at home, then buy it. Furniture is a preview.
struct ShopView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openTab) private var openTab
    @State private var showPaywall = false
    /// The coat being tried on. Nil shows the one it's wearing.
    @State private var preview: AlienCoat?
    @State private var loaded = false
    @State private var busy = false
    @State private var message: String?
    @State private var pops = 0
    @State private var bursts = 0
    @State private var cheering = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    private var wallet: Wallet? { app.stats.wallet }
    private var worn: AlienCoat { app.companion?.coat ?? .original }
    private var shown: AlienCoat { preview ?? worn }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TopBar()

                Text("Shop")
                    .font(Theme.title(.largeTitle))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 10) {
                    hero
                    if let wallet, app.companion != nil {
                        action(wallet)
                    }
                    if let message {
                        ErrorText(message: message)
                    }
                }

                outfits

                if PaywallStore.isOpen {
                    proCard
                }

                if let streak = app.stats.streak {
                    section("Streak") { freezeCard(streak) }
                }

                furniture
            }
            .tabPagePadding()
        }
        .journalScreen()
        .refreshable { await load() }
        .task(id: app.userId) { await load() }
        .onAppear { Task { await load() } }
        .onDisappear { preview = nil }
        .onChange(of: app.userId) {
            preview = nil
            message = nil
            loaded = false
        }
        .task(id: bursts) {
            guard bursts > 0 else { return }
            cheering = true
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { cheering = false }
        }
        .onDisappear { cheering = false }
        .fullScreenCover(isPresented: $showPaywall) {
            DetourPaywall()
        }
    }

    private var hero: some View {
        var trying = app.companion
        trying?.coat = shown
        return AlienHomeRoom(
            companion: trying,
            stage: GrowthStage.at(xp: wallet?.xp ?? 0),
            height: 250,
            cheering: cheering,
            pop: pops
        )
        .overlay { ConfettiBurst(trigger: bursts) }
    }

    // MARK: Outfits

    @ViewBuilder
    private func action(_ wallet: Wallet) -> some View {
        let coat = shown
        let price = wallet.coatPrices[coat.rawValue] ?? 0
        if coat == worn {
            Button("Wearing") {}
                .buttonStyle(PrimaryButtonStyle(enabled: false))
                .disabled(true)
                .accessibilityIdentifier("shop-action")
        } else if owns(coat, in: wallet) {
            Button("Wear") {
                app.recolorCompanion(coat)
                Haptics.success()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            .accessibilityIdentifier("shop-action")
        } else if wallet.coins >= price {
            Button {
                purchase { try await buy(coat) }
            } label: {
                HStack(spacing: 10) {
                    Text("Buy")
                    CoinLabel(amount: price)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)
            .accessibilityIdentifier("shop-action")
        } else {
            VStack(spacing: 10) {
                savings(coins: wallet.coins, price: price)
                Button("Find a quest") { openTab(.explore) }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("shop-action")
            }
        }
    }

    private func savings(coins: Int, price: Int) -> some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(Theme.divider)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.sun)
                            .frame(width: max(12, geo.size.width * Double(coins) / Double(max(price, 1))))
                    }
                }
                .frame(height: 12)
            CoinLabel(amount: price, prefix: "\(coins) / ")
                .font(Theme.body(.subheadline).weight(.bold))
                .monospacedDigit()
        }
        .paperCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(coins) of \(price) coins")
    }

    private var outfits: some View {
        section("Outfits") {
            if let companion = app.companion, let wallet {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AlienCoat.allCases, id: \.self) { coat in
                        coatTile(coat, alien: companion.alien, wallet: wallet)
                    }
                }
            } else if loaded && wallet == nil {
                StatusPanel(title: "Can't load the shop", message: "Check your connection.") {
                    loaded = false
                    Task { await load() }
                }
            } else {
                LoadingPanel(label: "Loading")
            }
        }
    }

    private func coatTile(_ coat: AlienCoat, alien: Alien, wallet: Wallet) -> some View {
        let selected = shown == coat
        return Button {
            guard shown != coat else { return }
            preview = coat
            message = nil
            pops += 1
            Haptics.tick()
        } label: {
            VStack(spacing: 8) {
                AlienView(alien: alien, coat: coat).frame(height: 70)
                Text(coat == .original ? "Classic" : coat.rawValue.capitalized)
                    .font(Theme.body(.subheadline).weight(.bold))
                    .foregroundStyle(Theme.ink)
                // Owned tiles keep the line's height, so a row stays even.
                ZStack {
                    CoinLabel(amount: 0).hidden()
                    if !owns(coat, in: wallet) {
                        CoinLabel(amount: wallet.coatPrices[coat.rawValue] ?? 0)
                    }
                }
                .font(Theme.body(.subheadline).weight(.bold))
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 140)
            .background(selected ? Theme.lime : .white, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if coat == worn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Theme.plum, in: Circle())
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(busy)
        .accessibilityIdentifier("shop-coat-\(coat.rawValue)")
        .accessibilityValue(coat == worn ? "Wearing" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func owns(_ coat: AlienCoat, in wallet: Wallet) -> Bool {
        coat == .original || coat == worn || wallet.ownedCoats.contains(coat.rawValue)
    }

    // MARK: Pro, freezes, furniture

    private var proCard: some View {
        Button {
            showPaywall = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Detour Pro")
                        .font(Theme.title(.title3))
                        .foregroundStyle(Theme.canvas)
                    if let end = WelcomeDeal().end(userID: app.userId) {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            if context.date < end {
                                Text("Welcome price ends in \(WelcomeDeal.countdown(to: end, from: context.date))")
                                    .font(Theme.body(.footnote).weight(.heavy))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.lime)
                            }
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                LimeCircleCTA(label: "")
                    .accessibilityHidden(true)
            }
            .paperCard(Theme.plum)
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityIdentifier("shop-pro")
    }

    private func freezeCard(_ streak: StreakStatus) -> some View {
        let full = streak.freezes >= streak.maxFreezes
        let affordable = (wallet?.coins ?? 0) >= streak.freezePrice
        return HStack(spacing: 12) {
            Snowflake()
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 6) {
                Text("Streak freeze")
                    .font(Theme.title(.headline))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 4) {
                    ForEach(0..<max(streak.maxFreezes, 0), id: \.self) { slot in
                        Snowflake(filled: slot < streak.freezes)
                            .frame(width: 18, height: 18)
                    }
                    Text("\(streak.freezes)/\(streak.maxFreezes)")
                        .font(Theme.body(.footnote).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.inkSoft)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(streak.freezes) of \(streak.maxFreezes) held")
            }
            Spacer(minLength: 0)
            Button {
                purchase { try await buyFreeze() }
            } label: {
                Group {
                    if full {
                        Text("Full").foregroundStyle(Theme.inkSoft)
                    } else {
                        CoinLabel(amount: streak.freezePrice)
                    }
                }
                .font(Theme.title(.headline))
                .padding(.horizontal, 16)
                .frame(minWidth: 72, minHeight: Theme.target)
                .background(full || !affordable ? Theme.divider : Theme.sun, in: Capsule())
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(busy || full || !affordable)
            .accessibilityIdentifier("shop-freeze")
            .accessibilityLabel(full ? "Full" : "Buy a streak freeze, \(streak.freezePrice) coins")
        }
        .paperCard()
    }

    private var furniture: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                heading("Furniture")
                Text("Soon")
                    .font(Theme.body(.footnote).weight(.heavy))
                    .foregroundStyle(Theme.plum)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.white, in: Capsule())
            }
            HStack(spacing: 8) {
                ForEach(Furniture.allCases, id: \.self) { item in
                    FurnitureArt(item: item)
                        .padding(8)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .background(item.tint, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.rawValue.capitalized), coming soon")
                }
            }
            .padding(8)
            .background(.white, in: RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(Theme.title(.title2))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(title)
            content()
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
            }
        }
    }

    private func buy(_ coat: AlienCoat) async throws {
        let user = app.userId
        try await app.stats.buy(coat, api: app.api)
        guard app.userId == user else { return }
        app.recolorCompanion(coat)
        Haptics.success()
        bursts += 1
    }

    private func buyFreeze() async throws {
        let user = app.userId
        try await app.stats.buyFreeze(api: app.api)
        guard app.userId == user else { return }
        Haptics.success()
    }
}
