import Foundation

/// Days in a row with a detour. The server works it out, freezes included.
struct StreakStatus: Decodable, Equatable, Sendable {
    struct Day: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable { case quest, freeze }
        /// "2027-01-15", on the phone's own calendar.
        var day: String
        var kind: Kind
    }

    struct Milestone: Decodable, Equatable, Sendable {
        var days: Int
        var coins: Int
    }

    var current: Int
    var longest: Int
    var doneToday: Bool
    var today: String
    var freezes: Int
    var maxFreezes: Int
    var freezePrice: Int
    var days: [Day]
    var nextMilestone: Milestone?
}

/// Days two friends both kept. It grows when both do a detour.
struct FriendStreak: Codable, Equatable, Sendable {
    var current: Int
    var longest: Int
    var youDone: Bool
    var theyDone: Bool
    var today: String
    /// The last seven days you both kept.
    var days: [StreakStatus.Day]

    var doneToday: Bool { youDone && theyDone }
}

/// What one completed detour did to the streak.
struct StreakGain: Codable, Equatable, Hashable, Sendable {
    var current: Int
    var extended: Bool
    var milestoneCoins: Int
    var freezeEarned: Bool
}

enum StreakAPI {
    static func load(_ api: APIClient) async throws -> StreakStatus {
        try await api.send("GET", "/streak")
    }

    static func buyFreeze(_ api: APIClient) async throws -> StreakStatus {
        try await api.send("POST", "/shop/freeze/buy", body: EmptyBody())
    }
}
