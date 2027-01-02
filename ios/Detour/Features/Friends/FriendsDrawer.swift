import SwiftUI

/// Everyone you know, in the panel that slides in from the right. The parent does the sliding.
struct FriendsDrawer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabBarHeight) private var tabBarHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let friends: FriendsResponse
    var onPick: (Person) -> Void
    var onFind: () -> Void
    var onChange: () -> Void
    var onClose: () -> Void

    @State private var query = ""
    /// The list with your own changes in it, until the next one loads.
    @State private var local: FriendsResponse?
    @State private var busy: Set<String> = []
    @State private var errorMessage: String?
    @State private var removing: Person?
    @State private var safetyMember: Member?
    /// Goes up with each new friendship, for one pop.
    @State private var friended = 0

    private var motion: Animation? { reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25) }

    private var shown: FriendsResponse { local ?? friends }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if !shown.people.isEmpty {
                searchField
            }
            if let errorMessage {
                CrewBanner(text: errorMessage)
            }
            list
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 30, style: .continuous)
                .fill(Theme.canvas)
                .ignoresSafeArea()
        }
        .overlay { ConfettiBurst(trigger: friended) }
        .tint(Theme.plum)
        .accessibilityAction(.escape, onClose)
        .onChange(of: friends) { _, _ in local = nil }
        .confirmationDialog(
            "Remove @\(removing?.handle ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { person in
            Button("Remove friend", role: .destructive) { change(.remove, person) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $safetyMember) { member in
            CrewSafetySheet(member: member) {
                local = FriendsLogic.removing(member.id, from: shown)
                onChange()
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Friends")
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: onFind) {
                Image(systemName: "person.badge.plus")
                    .font(.headline)
                    .foregroundStyle(Theme.plum)
                    .frame(width: Theme.target, height: Theme.target)
                    .background(.white, in: Circle())
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityLabel("Find friends")
            .accessibilityIdentifier("friends-find")
        }
        .padding(.leading, 6)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
            TextField("Search", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .frame(minHeight: Theme.target)
                .accessibilityLabel("Search friends")
                .accessibilityIdentifier("friends-search")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.inkSoft)
                        .frame(width: Theme.target, height: Theme.target)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var list: some View {
        let searching = !query.isEmpty && !shown.people.isEmpty
        // Someone with a pending request shows once, in that section, unless you searched for them.
        let pending = Set((shown.incoming + shown.outgoing).map(\.id))
        let people = searching
            ? FriendsLogic.filtered(shown.people, query: query)
            : shown.people.filter { !pending.contains($0.id) }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                if searching {
                    ForEach(people.map { Entry(kind: .person, person: $0) }, content: entry)
                    if people.isEmpty {
                        empty("No matches")
                    }
                } else if shown.people.isEmpty && pending.isEmpty {
                    empty("No friends yet")
                } else {
                    if !shown.incoming.isEmpty {
                        CrewEyebrow(text: "Requests").padding(.horizontal, 6)
                        ForEach(shown.incoming.map { Entry(kind: .incoming, person: $0) }, content: entry)
                    }
                    if shown.people.contains(where: { $0.relation == .friend }) {
                        AdventurousCard().padding(.vertical, 6)
                    }
                    ForEach(people.map { Entry(kind: .person, person: $0) }, content: entry)
                    if !shown.outgoing.isEmpty {
                        CrewEyebrow(text: "Pending").padding(.horizontal, 6).padding(.top, 8)
                        ForEach(shown.outgoing.map { Entry(kind: .outgoing, person: $0) }, content: entry)
                    }
                }
            }
            .animation(motion, value: shown)
        }
        .scrollDismissesKeyboard(.interactively)
        .contentMargins(.bottom, tabBarHeight + 12, for: .scrollContent)
    }

    private func empty(_ text: String) -> some View {
        VStack(spacing: 4) {
            AlienView(companion: app.companion)
                .frame(width: 110)
                .padding(.top, 12)
            title(text)
            CrewPrimaryButton(title: "Find friends", action: onFind)
        }
        .frame(maxWidth: .infinity)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(Theme.title(.title3))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
    }

    /// The section is part of the ID, or someone who changes section keeps their old row's buttons.
    private struct Entry: Identifiable {
        enum Kind { case incoming, person, outgoing }
        let kind: Kind
        let person: Person
        var id: String { "\(kind)-\(person.id)" }
    }

    @ViewBuilder
    private func entry(_ entry: Entry) -> some View {
        Group {
            switch entry.kind {
            case .incoming: incomingRow(entry.person)
            case .person: row(entry.person)
            case .outgoing: outgoingRow(entry.person)
            }
        }
        .transition(.opacity)
    }

    private func row(_ person: Person) -> some View {
        HStack(spacing: 4) {
            who(person)
            menu(person)
        }
    }

    private func incomingRow(_ person: Person) -> some View {
        VStack(spacing: 6) {
            row(person)
            HStack(spacing: 8) {
                small("Accept", fill: Theme.lime, person: person) { change(.add, person) }
                small("Decline", fill: .white, person: person) { change(.remove, person) }
            }
        }
        .padding(.bottom, 8)
    }

    private func outgoingRow(_ person: Person) -> some View {
        HStack(spacing: 4) {
            who(person)
            small("Cancel", fill: .white, person: person) { change(.remove, person) }
                .fixedSize()
                .accessibilityLabel("Cancel request to \(person.handle)")
            menu(person)
        }
    }

    private func who(_ person: Person) -> some View {
        Button { onPick(person) } label: {
            FriendLabel(person: person, showsStreak: true)
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityIdentifier("friend-row-\(person.handle)")
    }

    private func small(_ title: String, fill: Color, person: Person, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.body(.subheadline).weight(.heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .background(fill, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(fill == .white ? 0.14 : 0), lineWidth: 2))
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(busy.contains(person.id))
        .opacity(busy.contains(person.id) ? 0.55 : 1)
    }

    private func menu(_ person: Person) -> some View {
        Menu {
            switch person.relation {
            case .none:
                Button("Add friend") { change(.add, person) }
            case .incoming:
                Button("Accept request") { change(.add, person) }
            case .outgoing:
                Button("Cancel request") { change(.remove, person) }
            case .friend:
                Button("Remove friend", role: .destructive) { removing = person }
            }
            // The sheet holds both reporting and blocking.
            Button("Report or block") { safetyMember = person.member }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.bold))
                .foregroundStyle(Theme.plum)
                .frame(minWidth: Theme.target, minHeight: Theme.target)
                .contentShape(Rectangle())
        }
        .disabled(busy.contains(person.id))
        .accessibilityLabel("Options for \(person.handle)")
        .accessibilityIdentifier("friend-menu-\(person.handle)")
    }

    private func change(_ change: FriendsLogic.Change, _ person: Person) {
        guard busy.insert(person.id).inserted else { return }
        errorMessage = nil
        Task {
            defer { busy.remove(person.id) }
            do {
                let saved = try await FriendsLogic.apply(change, to: person, api: app.api)
                withAnimation(motion) { local = FriendsLogic.merging(saved, into: shown) }
                if saved.relation == .friend, change == .add { friended += 1 }
                onChange()
            } catch {
                errorMessage = FriendsLogic.message(for: error)
            }
        }
    }
}

/// Picture, username and alien name, as one row.
struct FriendLabel: View {
    let person: Person
    var size: CGFloat = 48
    var showsStreak = false

    var body: some View {
        HStack(spacing: 12) {
            PersonPortrait(person: person, size: size)
            VStack(alignment: .leading, spacing: 2) {
                Text("@\(person.handle)")
                    .font(Theme.body(.body).weight(.heavy))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let name = person.alien?.name, !name.isEmpty {
                    Text(name)
                        .font(Theme.body(.subheadline))
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showsStreak, let streak = person.friendStreak, streak.current > 0 {
                FriendStreakBadge(streak: streak)
                    .modifier(FlameMoment(friendId: person.id, streak: streak))
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: size + 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Their alien from the shoulders up, in a circle.
struct PersonPortrait: View {
    let person: Person
    var size: CGFloat = 48

    var body: some View {
        // No crew order to go by here, so the wall comes from who they are.
        let seed = person.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let alien = person.alien?.alien ?? ClearingStage.standIn(for: person.id)
        let walls = [Theme.lavender, Theme.sky, Theme.sun]
        return walls[seed % walls.count]
            .overlay(alignment: .top) {
                AlienView(alien: alien, coat: person.alien?.coat ?? .original, outfit: person.alien?.outfit ?? Outfit.none)
                    .frame(width: size * (alien == .noodle ? 0.58 : 0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(y: size * 0.1)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
