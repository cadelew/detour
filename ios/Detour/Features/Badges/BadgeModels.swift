import Foundation

/// Something you have tried: a kind of quest, or a number of different quests or places. Badges pay nothing.
struct Badge: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: String
    /// "category", "quests" or "places".
    var kind: String
    var title: String
    var earnedAt: String?
    var have: Int
    var need: Int

    var earned: Bool { earnedAt != nil }
    var progress: Double { need > 0 ? min(1, Double(have) / Double(need)) : 1 }
}

struct BadgesResponse: Codable, Equatable, Sendable {
    var badges: [Badge]
}

enum BadgesAPI {
    static func load(_ api: APIClient) async throws -> [Badge] {
        let response: BadgesResponse = try await api.send("GET", "/badges")
        return response.badges
    }
}
