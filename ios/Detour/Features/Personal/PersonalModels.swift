import Foundation

struct Quest: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var description: String
    var category: String
    var place: String
    var lat: Double?
    var lng: Double?
    var minutes: Int
    var totalMinutes: Int
    var distanceM: Int?
    var costCents: Int
    var minParty: Int
    var maxParty: Int
    var stepFree: Bool
    var safety: String
    var xp: Int
    var coins: Int?
    var reason: String

    var isPortable: Bool {
        lat == nil && lng == nil && distanceM == nil
    }

    var coordinate: (lat: Double, lng: Double)? {
        guard let lat, let lng else { return nil }
        return (lat, lng)
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, category, place, lat, lng
        case minutes, totalMinutes, distanceM, costCents
        case minParty, maxParty, stepFree, safety, xp, coins, reason
    }

    init(
        id: String,
        title: String,
        description: String,
        category: String,
        place: String,
        lat: Double?,
        lng: Double?,
        minutes: Int,
        totalMinutes: Int,
        distanceM: Int?,
        costCents: Int,
        minParty: Int,
        maxParty: Int,
        stepFree: Bool,
        safety: String,
        xp: Int,
        coins: Int? = nil,
        reason: String
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.category = category
        self.place = place
        self.lat = lat
        self.lng = lng
        self.minutes = minutes
        self.totalMinutes = totalMinutes
        self.distanceM = distanceM
        self.costCents = costCents
        self.minParty = minParty
        self.maxParty = maxParty
        self.stepFree = stepFree
        self.safety = safety
        self.xp = xp
        self.coins = coins
        self.reason = reason
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decode(String.self, forKey: .description)
        category = try container.decode(String.self, forKey: .category)
        place = try container.decode(String.self, forKey: .place)
        lat = try Self.decodeRequiredNullable(Double.self, from: container, key: .lat, decoder: decoder)
        lng = try Self.decodeRequiredNullable(Double.self, from: container, key: .lng, decoder: decoder)
        minutes = try container.decode(Int.self, forKey: .minutes)
        totalMinutes = try container.decode(Int.self, forKey: .totalMinutes)
        distanceM = try Self.decodeRequiredNullable(Int.self, from: container, key: .distanceM, decoder: decoder)
        costCents = try container.decode(Int.self, forKey: .costCents)
        minParty = try container.decode(Int.self, forKey: .minParty)
        maxParty = try container.decode(Int.self, forKey: .maxParty)
        stepFree = try container.decode(Bool.self, forKey: .stepFree)
        safety = try container.decode(String.self, forKey: .safety)
        xp = try container.decode(Int.self, forKey: .xp)
        coins = try container.decodeIfPresent(Int.self, forKey: .coins)
        reason = try container.decode(String.self, forKey: .reason)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(description, forKey: .description)
        try container.encode(category, forKey: .category)
        try container.encode(place, forKey: .place)
        try encodeNullable(lat, forKey: .lat, in: &container)
        try encodeNullable(lng, forKey: .lng, in: &container)
        try container.encode(minutes, forKey: .minutes)
        try container.encode(totalMinutes, forKey: .totalMinutes)
        try encodeNullable(distanceM, forKey: .distanceM, in: &container)
        try container.encode(costCents, forKey: .costCents)
        try container.encode(minParty, forKey: .minParty)
        try container.encode(maxParty, forKey: .maxParty)
        try container.encode(stepFree, forKey: .stepFree)
        try container.encode(safety, forKey: .safety)
        try container.encode(xp, forKey: .xp)
        try container.encodeIfPresent(coins, forKey: .coins)
        try container.encode(reason, forKey: .reason)
    }

    private func encodeNullable<T: Encodable>(
        _ value: T?,
        forKey key: CodingKeys,
        in container: inout KeyedEncodingContainer<CodingKeys>
    ) throws {
        if let value {
            try container.encode(value, forKey: key)
        } else {
            try container.encodeNil(forKey: key)
        }
    }

    private static func decodeRequiredNullable<T: Decodable>(
        _ type: T.Type,
        from container: KeyedDecodingContainer<CodingKeys>,
        key: CodingKeys,
        decoder: Decoder
    ) throws -> T? {
        guard container.contains(key) else {
            throw DecodingError.keyNotFound(
                key,
                .init(codingPath: decoder.codingPath, debugDescription: "\(key.stringValue) is required")
            )
        }
        return try container.decode(T?.self, forKey: key)
    }
}

struct QuestSession: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var quest: Quest
    var acceptedAt: String
    var expiresAt: String
}

struct Memory: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var sessionId: String
    var questId: String
    var title: String
    var category: String
    var place: String
    var completedAt: String
    var xpAwarded: Int
    var method: String
}

struct TodayFeed: Equatable, Sendable {
    var quests: [Quest]
    var active: QuestSession?
    var totalXP: Int
}

struct QuestCatalog: Codable, Equatable, Sendable {
    var quests: [Quest]
}

struct MemoryJournal: Codable, Equatable, Sendable {
    var memories: [Memory]
}

struct RecapSummary: Equatable, Sendable {
    var month: String
    var count: Int
    var xp: Int
    var topCategory: String?
}

struct CompleteOutcome: Codable, Equatable, Sendable {
    var memory: Memory
    var totalXP: Int
    var coinsAwarded: Int?
    var streak: StreakGain?
    var newBadges: [Badge]?
}

struct CompleteBody: Encodable, Sendable {
    var method: String
}

extension TodayFeed: Decodable {
    enum CodingKeys: String, CodingKey {
        case quests, active, totalXP
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        quests = try container.decode([Quest].self, forKey: .quests)
        guard container.contains(.active) else {
            throw DecodingError.keyNotFound(
                CodingKeys.active,
                .init(codingPath: decoder.codingPath, debugDescription: "active is required")
            )
        }
        active = try container.decode(QuestSession?.self, forKey: .active)
        totalXP = try container.decode(Int.self, forKey: .totalXP)
    }
}

extension RecapSummary: Decodable {
    enum CodingKeys: String, CodingKey {
        case month, count, xp, topCategory
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        month = try container.decode(String.self, forKey: .month)
        count = try container.decode(Int.self, forKey: .count)
        xp = try container.decode(Int.self, forKey: .xp)
        guard container.contains(.topCategory) else {
            throw DecodingError.keyNotFound(
                CodingKeys.topCategory,
                .init(codingPath: decoder.codingPath, debugDescription: "topCategory is required")
            )
        }
        topCategory = try container.decode(String?.self, forKey: .topCategory)
    }
}

enum PersonalRoute: Hashable {
    case quest(String)
    case session(QuestSession)
    case completion(Memory, totalXP: Int, coins: Int)
    case memory(Memory)
    case recap
}
