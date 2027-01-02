import Foundation

/// This week's race between you and your friends: who has tried the most kinds of quests and different quests.
struct AdventurousRace: Decodable, Equatable, Sendable {
    struct Standing: Decodable, Equatable, Identifiable, Sendable {
        var id: String
        var handle: String
        var alien: Companion?
        var score: Int
        var categories: Int
        var quests: Int
        var you: Bool
    }

    var endsAt: String
    /// Highest score first. You are always in it.
    var standings: [Standing]
    /// Last week's winners. Ties share the title.
    var champions: [String]

    var ends: Date? { WireDate.parse(endsAt) }
}

extension AdventurousRace.Standing {
    private enum CodingKeys: String, CodingKey { case id, handle, alien, score, categories, quests, you }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        handle = try values.decode(String.self, forKey: .handle)
        // A kind this version can't draw gets a stand-in, as in the friends list.
        alien = try? values.decodeIfPresent(Companion.self, forKey: .alien)
        score = try values.decode(Int.self, forKey: .score)
        categories = try values.decode(Int.self, forKey: .categories)
        quests = try values.decode(Int.self, forKey: .quests)
        you = try values.decode(Bool.self, forKey: .you)
    }
}

enum AdventurousAPI {
    static func load(_ api: APIClient) async throws -> AdventurousRace {
        try await api.send("GET", "/adventurous")
    }
}
