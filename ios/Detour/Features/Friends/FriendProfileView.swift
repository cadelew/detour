import SwiftUI

/// A friend or crewmate up close: their alien, the streak you share, and how they are doing.
struct FriendProfileView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    /// As the list had them, so the top is there before the rest loads.
    let person: Person
    var crews: [Crew] = []
    /// Last week's most adventurous.
    var champion = false
    /// Left out where there is nowhere to go from, and then there is no button.
    var onRoute: ((CrewRoute) -> Void)?
    var onInvite: () -> Void = {}
    var onChange: () -> Void

    @State private var profile: PersonProfile?
    @State private var errorMessage: String?
    @State private var confirmRemove = false
    @State private var showSafety = false
    @State private var isWorking = false
    @State private var friended = 0

    private var current: Person { profile?.person ?? person }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.margin) {
                header
                who
                if let errorMessage {
                    CrewBanner(text: errorMessage) { Task { await load() } }
                }
                if let streak = current.friendStreak {
                    streakCard(streak)
                }
                if let profile {
                    stats(profile)
                } else if errorMessage == nil {
                    SkeletonRows(count: 3, height: 66)
                }
            }
            .padding(Theme.margin)
        }
        .safeAreaInset(edge: .bottom) {
            if let onRoute {
                FriendActionButton(
                    person: current, crews: crews, onRoute: onRoute, onInvite: onInvite,
                    onChange: {
                        onChange()
                        Task { await load() }
                    },
                    onFriended: { friended += 1 }
                )
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 8)
            }
        }
        .background(WallView())
        .overlay { ConfettiBurst(trigger: friended) }
        .tint(Theme.plum)
        .task { await load() }
        .confirmationDialog("Remove @\(person.handle)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove friend", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showSafety) {
            CrewSafetySheet(member: person.member) {
                onChange()
                dismiss()
            }
        }
    }

    private var header: some View {
        HStack {
            Menu {
                if current.relation == .friend {
                    Button("Remove friend", role: .destructive) { confirmRemove = true }
                }
                Button("Report or block") { showSafety = true }
            } label: {
                circle("ellipsis")
            }
            .disabled(isWorking)
            .accessibilityLabel("Options for \(person.handle)")
            .accessibilityIdentifier("friend-profile-menu")
            Spacer()
            Button { dismiss() } label: { circle("xmark") }
                .buttonStyle(SquishButtonStyle())
                .accessibilityLabel("Close")
        }
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.headline.weight(.bold))
            .foregroundStyle(Theme.ink)
            .frame(width: Theme.target, height: Theme.target)
            .background(.white, in: Circle())
    }

    private var who: some View {
        VStack(spacing: 6) {
            PokeableAlien(
                alien: current.alien?.alien ?? ClearingStage.standIn(for: person.id),
                coat: current.alien?.coat ?? .original,
                outfit: current.alien?.outfit ?? Outfit.none,
                name: current.alien?.name ?? "Their alien",
                height: 170,
                cheering: current.friendStreak?.doneToday == true
            )
            Text("@\(current.handle)")
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("friend-profile-handle")
            if champion {
                ChampionRibbon()
            }
            HStack(spacing: 8) {
                if let name = current.alien?.name, !name.isEmpty { tag(name, fill: .white) }
                if let profile { tag(GrowthStage.at(xp: profile.xp).title, fill: Theme.sun) }
            }
        }
    }

    private func tag(_ text: String, fill: Color) -> some View {
        Text(text)
            .font(Theme.body(.subheadline).weight(.bold))
            .foregroundStyle(Theme.plum)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(fill, in: Capsule())
    }

    // MARK: Streak

    private func streakCard(_ streak: FriendStreak) -> some View {
        VStack(spacing: 14) {
            Text("Friend streak")
                .font(Theme.title(.headline))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 20) {
                face(done: streak.youDone, label: "You") {
                    AlienFace(companion: app.companion).background(Theme.sky, in: Circle())
                }
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(streak.doneToday ? Color.streakFlame : Theme.ink.opacity(0.3))
                    Text("\(streak.current)")
                        .foregroundStyle(Theme.ink)
                        .monospacedDigit()
                }
                .font(Theme.title(.largeTitle))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(streak.current) days")
                .modifier(FlameMoment(friendId: person.id, streak: streak))
                face(done: streak.theyDone, label: "@\(current.handle)") {
                    PersonPortrait(person: current, size: 56)
                }
            }
            StreakWeekRow(today: streak.today, kinds: StreakLogic.kinds(streak.days))
        }
        .frame(maxWidth: .infinity)
        .paperCard()
    }

    /// A tick once that person has gone out today.
    private func face(done: Bool, label: String, @ViewBuilder portrait: () -> some View) -> some View {
        portrait()
            .frame(width: 56, height: 56)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle.dotted")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(done ? Color.streakFlame : Theme.inkSoft)
                    .background(.white, in: Circle())
                    .offset(x: 5, y: 3)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label), \(done ? "done today" : "not done today")")
    }

    // MARK: Stats

    private func stats(_ profile: PersonProfile) -> some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            stat("flame.fill", Theme.peach, "\(profile.streak.current)", "Streak")
            stat("trophy.fill", Theme.sun, "\(profile.streak.longest)", "Longest")
            if let since = profile.friendsSince.flatMap({ FriendsLogic.timeSince($0) }) {
                stat("heart.fill", Theme.pink, since, "Friends for")
            }
            if let since = FriendsLogic.timeSince(profile.joinedAt) {
                stat("calendar", Theme.sky, since, "On Detour for")
            }
            stat("map.fill", Theme.sage, "\(profile.quests)", "Quests")
            stat("sparkles", Theme.lavender, profile.xp.formatted(), "XP")
        }
    }

    private func stat(_ symbol: String, _ fill: Color, _ value: String, _ label: String) -> some View {
        HStack(spacing: 10) {
            ProfileIcon(symbol: symbol, fill: fill)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(Theme.title(.headline))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(label)
                    .font(Theme.body(.caption).weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(minHeight: 40)
        .paperCard(padding: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value)")
    }

    // MARK: Data

    private func load() async {
        errorMessage = nil
        do {
            profile = try await FriendsAPI.profile(api: app.api, userId: person.id)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = FriendsLogic.message(for: error)
        }
    }

    private func remove() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                _ = try await FriendsLogic.apply(.remove, to: current, api: app.api)
                onChange()
                dismiss()
            } catch {
                errorMessage = FriendsLogic.message(for: error)
            }
        }
    }
}

/// A flame and the days you share. Gray until both of you have gone today.
struct FriendStreakBadge: View {
    var streak: FriendStreak

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "flame.fill")
                .foregroundStyle(streak.doneToday ? Color.streakFlame : Theme.ink.opacity(0.3))
            Text("\(streak.current)")
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
        }
        .font(Theme.title(.headline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(streak.current) day friend streak, \(streak.doneToday ? "done today" : "not done today")")
    }
}

/// The first time each day you see that you've both gone out, the flame hops and pops.
struct FlameMoment: ViewModifier {
    let friendId: String
    let streak: FriendStreak

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moments = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 1.0, trigger: moments) { [reduceMotion] view, scale in
                view.scaleEffect(reduceMotion ? 1 : scale)
            } keyframes: { _ in
                CubicKeyframe(1.5, duration: 0.18)
                CubicKeyframe(0.9, duration: 0.14)
                CubicKeyframe(1, duration: 0.16)
            }
            .overlay { ConfettiBurst(trigger: moments).frame(width: 200, height: 200) }
            .onAppear(perform: mark)
            .onChange(of: streak.doneToday) { _, _ in mark() }
    }

    /// Kept per account, so a second person on this phone gets their own.
    private func mark() {
        guard streak.doneToday, streak.current > 0 else { return }
        let key = FriendFlames.key(userId: app.userId)
        var seen = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        guard seen[friendId] != streak.today else { return }
        seen[friendId] = streak.today
        UserDefaults.standard.set(seen, forKey: key)
        moments += 1
        Haptics.success()
    }
}

/// The last day each friendship's flame was celebrated on this phone.
enum FriendFlames {
    static func key(userId: String) -> String { "detour.friend-flame.v1.\(userId)" }
}
