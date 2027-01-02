import Foundation

/// Someone you know on Detour, or could.
struct Person: Codable, Equatable, Sendable, Identifiable {
    enum Relation: String, Codable, Sendable { case none, incoming, outgoing, friend }

    var id: String
    var handle: String
    var alien: Companion? = nil
    var relation = Relation.none
    /// Crews you are both in.
    var crewIds: [String] = []
    /// Only between friends.
    var friendStreak: FriendStreak? = nil

    /// Friends and crewmates can be looked at up close.
    var hasProfile: Bool { relation == .friend || !crewIds.isEmpty }

    var member: Member { Member(id: id, handle: handle, alien: alien) }
}

extension Person {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        handle = try values.decode(String.self, forKey: .handle)
        // A kind this version can't draw falls back to a stand-in, not a list that won't load.
        alien = try? values.decodeIfPresent(Companion.self, forKey: .alien)
        relation = (try? values.decode(Relation.self, forKey: .relation)) ?? .none
        crewIds = try values.decodeIfPresent([String].self, forKey: .crewIds) ?? []
        friendStreak = try? values.decodeIfPresent(FriendStreak.self, forKey: .friendStreak)
    }
}

/// What a friend or crewmate's profile shows beyond the list.
struct PersonProfile: Decodable, Equatable, Sendable {
    struct Streak: Decodable, Equatable, Sendable {
        var current: Int
        var longest: Int
        var doneToday: Bool
    }

    var person: Person
    var joinedAt: String
    var friendsSince: String?
    var xp: Int
    var quests: Int
    var streak: Streak

    private enum CodingKeys: String, CodingKey { case joinedAt, friendsSince, xp, quests, streak }

    init(from decoder: Decoder) throws {
        person = try Person(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        joinedAt = try values.decode(String.self, forKey: .joinedAt)
        friendsSince = try values.decodeIfPresent(String.self, forKey: .friendsSince)
        xp = try values.decode(Int.self, forKey: .xp)
        quests = try values.decode(Int.self, forKey: .quests)
        streak = try values.decode(Streak.self, forKey: .streak)
    }
}

struct FriendsResponse: Codable, Equatable, Sendable {
    /// Friends and crewmates, most shared crews first. You are not in it.
    var people: [Person] = []
    /// Requests waiting for your answer.
    var incoming: [Person] = []
    var outgoing: [Person] = []
}

struct PeopleSearchResponse: Codable, Equatable, Sendable {
    var people: [Person]
}

struct FriendRequestBody: Encodable, Equatable {
    var userId: String
}

enum FriendsAPI {
    static func list(api: APIClient) async throws -> FriendsResponse {
        try await api.send("GET", "/friends")
    }

    static func search(api: APIClient, query: String) async throws -> PeopleSearchResponse {
        // Usernames are only a-z, 0-9 and underscore, so there is nothing to escape once filtered.
        try await api.send("GET", "/people/search?q=\(FriendsSearch.cleaned(query))")
    }

    static func profile(api: APIClient, userId: String) async throws -> PersonProfile {
        try await api.send("GET", "/people/\(userId)")
    }

    /// Asks someone to be friends, or accepts if they already asked you.
    static func request(api: APIClient, userId: String) async throws -> Person {
        try await api.send("POST", "/friends", body: FriendRequestBody(userId: userId))
    }

    /// Ends a friendship, turns down a request, or takes back your own.
    static func remove(api: APIClient, userId: String) async throws -> OK {
        try await api.send("DELETE", "/friends/\(userId)")
    }
}

enum FriendsSearch {
    static let minimum = 3

    static func cleaned(_ raw: String) -> String {
        String(raw.lowercased().unicodeScalars.filter {
            ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_"
        }.map(Character.init).prefix(20))
    }
}
