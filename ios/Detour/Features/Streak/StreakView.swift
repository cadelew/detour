import SwiftUI

struct StreakView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var loadFailed = false
    @State private var buying = false
    @State private var buyError: String?
    /// Months back from this one, zero or less.
    @State private var monthOffset = 0
    @State private var friends: [Person] = []
    @State private var profile: Person?
    @ScaledMetric(relativeTo: .largeTitle) private var flameSize: CGFloat = 72
    @ScaledMetric(relativeTo: .largeTitle) private var countSize: CGFloat = 64

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.margin) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: Theme.target, height: Theme.target)
                            .background(.white, in: Circle())
                    }
                    .buttonStyle(SquishButtonStyle())
                    .accessibilityLabel("Close")
                }

                if let streak = app.stats.streak {
                    content(streak)
                } else if loadFailed {
                    LimeButton(title: "Try again") { Task { await load() } }
                } else {
                    ProgressView()
                        .tint(Theme.plum)
                        .frame(minHeight: 200)
                        .accessibilityLabel("Loading")
                }
            }
            .padding(Theme.margin)
        }
        .background(WallView())
        .tint(Theme.plum)
        .task { await load() }
        .sheet(item: $profile) { person in
            FriendProfileView(person: person) {
                app.invalidate()
                Task { await load() }
            }
                .environment(\.wall, Theme.lavender)
        }
    }

    private func load() async {
        loadFailed = false
        async let people = try? FriendsAPI.list(api: app.api).people
        await app.stats.refresh(app.api)
        loadFailed = app.stats.streak == nil
        if let people = await people { friends = FriendsLogic.byStreak(people) }
    }

    @ViewBuilder
    private func content(_ streak: StreakStatus) -> some View {
        let kinds = StreakLogic.kinds(streak.days)

        VStack(spacing: 0) {
            Image(systemName: "flame.fill")
                .font(.system(size: flameSize))
                .foregroundStyle(streak.doneToday ? Color.streakFlame : Theme.ink.opacity(0.3))
                .accessibilityHidden(true)
            Text("\(streak.current)")
                .font(.system(size: countSize, weight: .black, design: .rounded))
                .contentTransition(.numericText())
            Text("day streak")
                .font(Theme.title(.title2))
        }
        .foregroundStyle(Theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Streak, \(streak.current) days, \(streak.doneToday ? "done today" : "not done today")")
        .accessibilityAddTraits(.isHeader)

        PokeableAlien(companion: app.companion, height: 130, cheering: streak.doneToday)
            .padding(.top, 12)

        StreakWeekRow(today: streak.today, kinds: kinds)
            .paperCard(padding: 12)

        if !friends.isEmpty { friendsCard }

        milestones(streak)

        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                longestCard(streak)
                freezeCard(streak)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) {
                longestCard(streak)
                freezeCard(streak)
            }
        }

        if let buyError { ErrorText(message: buyError) }

        month(streak, kinds: kinds)

        StreakReminderCard()
    }

    private var friendsCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Friend streaks")
                .font(Theme.title(.headline))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(friends) { person in
                Button { profile = person } label: {
                    HStack(spacing: 8) {
                        FriendLabel(person: person, size: 44)
                        if let streak = person.friendStreak { FriendStreakBadge(streak: streak) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(SquishButtonStyle())
                .accessibilityIdentifier("friend-streak-\(person.handle)")
            }
        }
        .paperCard(padding: 12)
    }

    private func milestones(_ streak: StreakStatus) -> some View {
        let next = streak.nextMilestone ?? StreakLogic.nextMilestone(after: streak.current)
        return VStack(alignment: .leading, spacing: 12) {
            if let next {
                HStack {
                    Text("\(streak.current) / \(next.days) days")
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    CoinLabel(amount: next.coins, prefix: "+")
                }
                .font(Theme.title(.headline))
                .accessibilityElement(children: .combine)
            }
            ProgressView(value: StreakLogic.progress(current: streak.current))
                .tint(.streakFlame)
                .accessibilityLabel("Progress to next milestone")
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StreakLogic.milestones, id: \.days) { milestone in
                            let reached = streak.current >= milestone.days
                            VStack(spacing: 6) {
                                Text("\(milestone.days)")
                                    .font(Theme.title(.headline))
                                    .foregroundStyle(reached ? .white : Theme.ink)
                                    .padding(8)
                                    .frame(minWidth: 48, minHeight: 48)
                                    .background(reached ? Color.streakFlame : Theme.ink.opacity(0.08), in: Capsule())
                                CoinLabel(amount: milestone.coins)
                                    .font(Theme.body(.caption).weight(.bold))
                            }
                            .id(milestone.days)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(milestone.days) days, \(milestone.coins) coins\(reached ? ", reached" : "")")
                        }
                    }
                }
                .onAppear {
                    if let next { proxy.scrollTo(next.days, anchor: .center) }
                }
            }
        }
        .paperCard()
    }

    private func longestCard(_ streak: StreakStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Longest")
                .font(Theme.body(.subheadline).weight(.bold))
                .foregroundStyle(Theme.inkSoft)
            Text("\(streak.longest)")
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
        .frame(maxHeight: .infinity, alignment: .top)
        .paperCard()
    }

    private func freezeCard(_ streak: StreakStatus) -> some View {
        let full = streak.freezes >= streak.maxFreezes
        let enabled = !full && (app.stats.wallet?.coins ?? 0) >= streak.freezePrice && !buying
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Freezes", systemImage: "snowflake")
                    .font(Theme.body(.subheadline).weight(.bold))
                    .foregroundStyle(Theme.inkSoft)
                Text("\(streak.freezes)/\(streak.maxFreezes)")
                    .font(Theme.title(.largeTitle))
                    .foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .combine)
            Button { Task { await buyFreeze() } } label: {
                CoinLabel(amount: streak.freezePrice)
                    .font(Theme.title(.headline))
                    .frame(maxWidth: .infinity, minHeight: Theme.target)
                    .background(enabled ? Theme.lime : Theme.ink.opacity(0.08), in: Capsule())
                    .opacity(enabled ? 1 : 0.5)
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(!enabled)
            .accessibilityLabel("Buy a freeze for \(streak.freezePrice) coins")
            .accessibilityIdentifier("streak-buy-freeze")
        }
        .paperCard()
    }

    private func buyFreeze() async {
        guard !buying else { return }
        buying = true
        buyError = nil
        defer { buying = false }
        do {
            try await app.stats.buyFreeze(api: app.api)
            Haptics.success()
        } catch {
            buyError = PersonalFailure.message(for: error)
        }
    }

    private func month(_ streak: StreakStatus, kinds: [String: StreakStatus.Day.Kind]) -> some View {
        let firstWeekday = Calendar.current.firstWeekday
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let cells = StreakLogic.monthGrid(of: streak.today, offset: monthOffset, firstWeekday: firstWeekday)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        var style = Date.FormatStyle.dateTime.month(.wide).year()
        style.timeZone = StreakLogic.calendar.timeZone
        let title = StreakLogic.month(of: streak.today, offset: monthOffset)?.formatted(style) ?? ""

        return VStack(spacing: 8) {
            HStack {
                monthButton("chevron.left", label: "Previous month",
                            enabled: StreakLogic.canGoBack(from: streak.today, offset: monthOffset)) { monthOffset -= 1 }
                Spacer()
                Text(title)
                    .font(Theme.title(.headline))
                    .foregroundStyle(Theme.ink)
                Spacer()
                monthButton("chevron.right", label: "Next month", enabled: monthOffset < 0) { monthOffset += 1 }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<7, id: \.self) { column in
                    Text(symbols[(firstWeekday - 1 + column) % 7])
                        .font(Theme.body(.caption).weight(.bold))
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityHidden(true)
                }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, kind: kinds[day], isToday: day == streak.today)
                    } else {
                        Color.clear.aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .paperCard(padding: 12)
    }

    private func dayCell(_ day: String, kind: StreakStatus.Day.Kind?, isToday: Bool) -> some View {
        let number = Int(day.suffix(2)) ?? 0
        let fill: Color = kind == .quest ? .streakFlame : kind == .freeze ? Theme.sky : isToday ? Theme.ink.opacity(0.12) : .clear
        return Circle()
            .fill(fill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Text("\(number)")
                    .font(Theme.body(.subheadline).weight(isToday ? .black : .medium))
                    .foregroundStyle(kind == .quest ? .white : Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(StreakWeekRow.label(day, kind: kind))
    }

    private func monthButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline.weight(.bold))
                .foregroundStyle(enabled ? Theme.ink : Theme.ink.opacity(0.25))
                .frame(width: Theme.target, height: Theme.target)
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}
