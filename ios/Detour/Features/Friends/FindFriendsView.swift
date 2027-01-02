import SwiftUI

/// Look someone up by username, and hand out your own.
struct FindFriendsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let friends: FriendsResponse
    var onChange: () -> Void

    @State private var query = ""
    @State private var results: [Person] = []
    /// The name the results answer. Anything else on screen is still being looked up.
    @State private var searched = ""
    @State private var searchError: String?
    @State private var attempt = 0
    @State private var busy: Set<String> = []
    @State private var actionError: String?
    @State private var editingUsername = false
    @State private var friended = 0

    /// The name to look up. The field keeps what was typed, since rewriting it mid-word drops letters.
    private var wanted: String { FriendsSearch.cleaned(query) }

    private struct Search: Equatable {
        var query: String
        var attempt: Int
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ownUsername
                    CrewField(title: "Username", text: $query, prompt: "@username")
                        .submitLabel(.search)
                    if let actionError {
                        CrewBanner(text: actionError)
                    }
                    found
                }
                .padding(CrewChrome.margin)
            }
            .scrollDismissesKeyboard(.interactively)
            .overlay { ConfettiBurst(trigger: friended) }
            .crewScreen(inSheet: true)
            .navigationTitle("Find friends")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onChange(of: wanted) { _, _ in
                searchError = nil
                actionError = nil
            }
            // A new name cancels the last lookup, so a slow answer can't replace a newer one.
            .task(id: Search(query: wanted, attempt: attempt)) { await search() }
            .sheet(isPresented: $editingUsername) {
                UsernameSheet()
            }
        }
    }

    @ViewBuilder
    private var ownUsername: some View {
        let handle = app.profile.handle
        if FriendsLogic.isGuest(handle) {
            CrewPrimaryButton(title: "Pick a username") { editingUsername = true }
        } else {
            HStack(spacing: 4) {
                Text("@\(handle)")
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.plum)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                ShareLink(item: "Add me on Detour: @\(handle)") {
                    icon("square.and.arrow.up")
                }
                .accessibilityLabel("Share your username")
                Button { editingUsername = true } label: {
                    icon("pencil")
                }
                .accessibilityLabel("Change username")
            }
            .paperCard(padding: 10)
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.bold))
            .foregroundStyle(Theme.plum)
            .frame(width: Theme.target, height: Theme.target)
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private var found: some View {
        if wanted.count < FriendsSearch.minimum {
            EmptyView()
        } else if let searchError {
            CrewBanner(text: searchError) {
                self.searchError = nil
                searched = ""
                attempt += 1
            }
        } else if searched != wanted {
            CrewLoadingState(label: "Searching")
        } else if results.isEmpty {
            noOne
        } else {
            ForEach(results) { person in
                HStack(spacing: 8) {
                    FriendLabel(person: person)
                    state(person)
                }
                .padding(8)
                .background(.white, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            }
        }
    }

    private var noOne: some View {
        VStack(spacing: 12) {
            AlienView(companion: app.companion)
                .frame(width: 120)
            Text("No one found")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
            if FriendsLogic.isGuest(app.profile.handle) {
                // The button above already asks for one.
                EmptyView()
            } else {
                ShareLink(item: "Add me on Detour: @\(app.profile.handle)") {
                    Text("Share your username").buttonFace()
                }
                .buttonStyle(SquishButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    @ViewBuilder
    private func state(_ person: Person) -> some View {
        switch person.relation {
        case .none: addButton("Add", person: person)
        case .incoming: addButton("Accept", person: person)
        case .outgoing: done("Requested")
        case .friend: done("Friends")
        }
    }

    private func addButton(_ title: String, person: Person) -> some View {
        Button { add(person) } label: {
            Text(title)
                .font(Theme.body(.subheadline).weight(.heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .frame(minWidth: Theme.target, minHeight: Theme.target)
                .background(Theme.lime, in: Capsule())
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(busy.contains(person.id))
        .opacity(busy.contains(person.id) ? 0.55 : 1)
        .accessibilityLabel("\(title) \(person.handle)")
    }

    private func done(_ title: String) -> some View {
        Text(title)
            .font(Theme.body(.subheadline).weight(.bold))
            .foregroundStyle(Theme.inkSoft)
            .padding(.horizontal, 8)
    }

    private func search() async {
        let wanted = wanted
        guard wanted.count >= FriendsSearch.minimum else {
            searched = ""
            results = []
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(350))
            let response = try await FriendsAPI.search(api: app.api, query: wanted)
            guard !Task.isCancelled else { return }
            results = response.people
            searched = wanted
            searchError = nil
        } catch {
            guard !Task.isCancelled else { return }
            searchError = FriendsLogic.message(for: error)
        }
    }

    private func add(_ person: Person) {
        guard busy.insert(person.id).inserted else { return }
        actionError = nil
        Task {
            defer { busy.remove(person.id) }
            do {
                let saved = try await FriendsLogic.apply(.add, to: person, api: app.api)
                if let index = results.firstIndex(where: { $0.id == saved.id }) {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25)) { results[index] = saved }
                }
                if saved.relation == .friend { friended += 1 }
                onChange()
            } catch {
                actionError = FriendsLogic.message(for: error)
            }
        }
    }
}
