import Foundation

enum FriendsLogic {
    // MARK: - Lists

    /// Matches a username or an alien's name, as you type.
    static func filtered(_ people: [Person], query: String) -> [Person] {
        var wanted = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if wanted.hasPrefix("@") { wanted.removeFirst() }
        guard !wanted.isEmpty else { return people }
        return people.filter {
            $0.handle.lowercased().contains(wanted) || ($0.alien?.name.lowercased().contains(wanted) ?? false)
        }
    }

    /// Shows a write's result right away, ahead of the reload.
    static func merging(_ person: Person, into response: FriendsResponse) -> FriendsResponse {
        var merged = response
        merged.incoming.removeAll { $0.id == person.id }
        merged.outgoing.removeAll { $0.id == person.id }
        if person.relation == .incoming { merged.incoming.insert(person, at: 0) }
        if person.relation == .outgoing { merged.outgoing.insert(person, at: 0) }

        // Friends and crewmates stay listed; anyone who is neither drops out.
        let listed = person.relation == .friend || !person.crewIds.isEmpty
        if let index = merged.people.firstIndex(where: { $0.id == person.id }) {
            if listed {
                merged.people[index] = person
            } else {
                merged.people.remove(at: index)
            }
        } else if listed {
            merged.people.append(person)
        }
        return merged
    }

    /// After a block they are gone from everywhere.
    static func removing(_ id: String, from response: FriendsResponse) -> FriendsResponse {
        FriendsResponse(
            people: response.people.filter { $0.id != id },
            incoming: response.incoming.filter { $0.id != id },
            outgoing: response.outgoing.filter { $0.id != id }
        )
    }

    /// Friends for the streak screen, longest running first.
    static func byStreak(_ people: [Person]) -> [Person] {
        people.filter { $0.friendStreak != nil }.sorted {
            ($1.friendStreak?.current ?? 0, $0.handle) < ($0.friendStreak?.current ?? 0, $1.handle)
        }
    }

    /// How long it has been, in its biggest unit: "3 months". The first day counts as one.
    static func timeSince(_ iso: String, now: Date = .now, calendar: Calendar = .current) -> String? {
        guard let start = WireDate.parse(iso) else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: now)).day ?? 0
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 1
        guard days >= 1 else { return formatter.string(from: DateComponents(day: 1)) }
        let parts = calendar.dateComponents([.year, .month, .day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: now))
        if let years = parts.year, years > 0 { return formatter.string(from: DateComponents(year: years)) }
        if let months = parts.month, months > 0 { return formatter.string(from: DateComponents(month: months)) }
        return formatter.string(from: DateComponents(day: days))
    }

    // MARK: - Writes

    enum Change {
        /// Asks, or accepts if they asked first.
        case add
        /// Unfriends, declines or cancels.
        case remove
    }

    @MainActor
    static func apply(_ change: Change, to person: Person, api: APIClient) async throws -> Person {
        switch change {
        case .add:
            let saved = try await FriendsAPI.request(api: api, userId: person.id)
            Haptics.success()
            return saved
        case .remove:
            _ = try await FriendsAPI.remove(api: api, userId: person.id)
            Haptics.tick()
            var gone = person
            gone.relation = .none
            gone.friendStreak = nil
            return gone
        }
    }

    /// The crew wording doesn't fit a person, so the two it would get wrong are said here.
    static func message(for error: Error) -> String {
        let failure = CrewFailure.from(error)
        switch failure {
        case .notFound, .blocked: return "Couldn't find them."
        default: return failure.message
        }
    }

    // MARK: - The friend card

    enum CardAction: Equatable {
        /// Shared crews you host.
        case plan([Crew])
        /// Shared crews someone else hosts.
        case visit([Crew])
        case invite, add, accept, requested
    }

    static func cardAction(for person: Person, crews: [Crew], userId: String) -> CardAction {
        let shared = crews.filter { crew in
            person.crewIds.contains(crew.id) || crew.members.contains { $0.id == person.id }
        }
        let hosted = shared.filter { CrewLogic.canCreatePlan($0, userId: userId) }
        if !hosted.isEmpty { return .plan(hosted) }
        if !shared.isEmpty { return .visit(shared) }
        switch person.relation {
        case .friend: return .invite
        case .none: return .add
        case .incoming: return .accept
        case .outgoing: return .requested
        }
    }

    // MARK: - Usernames

    static let guestPrefix = "guest_"
    static let usernameLength = 3...20

    /// The automatic name a new account gets. Nobody can search for it.
    static func isGuest(_ handle: String) -> Bool { handle.hasPrefix(guestPrefix) }

    static func isValidUsername(_ name: String) -> Bool {
        name == FriendsSearch.cleaned(name) && usernameLength.contains(name.count)
            && !isGuest(name) && NameFilter.isAllowed(name)
    }

    /// What to say under the field. A name that is only too short just leaves Save off.
    static func usernameError(_ name: String) -> String? {
        if isGuest(name) { return "Usernames can't start with \(guestPrefix)." }
        if !NameFilter.isAllowed(name) { return NameFilter.rejection }
        return nil
    }
}
