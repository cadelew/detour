import Foundation

// MARK: - Required-null decoding

/// Contract `T?` means the key is required and the value may be null.
enum CrewJSON {
    static func requiredNullable<T: Decodable, K: CodingKey>(
        _ type: T.Type,
        from container: KeyedDecodingContainer<K>,
        forKey key: K
    ) throws -> T? {
        guard container.contains(key) else {
            throw DecodingError.keyNotFound(
                key,
                DecodingError.Context(
                    codingPath: container.codingPath,
                    debugDescription: "Missing required key \(key.stringValue)"
                )
            )
        }
        if try container.decodeNil(forKey: key) {
            return nil
        }
        return try container.decode(T.self, forKey: key)
    }
}

// MARK: - Responses

struct CrewListResponse: Codable, Equatable, Sendable {
    var crews: [Crew]
    var limits: CrewLimits? = nil
}

/// What this account can still do. The server decides; the app only explains it.
struct CrewLimits: Codable, Equatable, Sendable {
    var pro: Bool
    var canCreate: Bool
    /// Every crew you are in, including ones that don't use your free spot.
    var total: Int
    var maxTotal: Int
}

struct Crew: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var ownerId: String
    var members: [Member]
    var invites: [InviteInfo]
    var plans: [Plan]
    /// Someone in this crew has Detour Pro, so it is bigger and uses nobody's free spot.
    var pro = false
    var maxMembers = 6
}

extension Crew {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        ownerId = try values.decode(String.self, forKey: .ownerId)
        members = try values.decode([Member].self, forKey: .members)
        invites = try values.decode([InviteInfo].self, forKey: .invites)
        plans = try values.decode([Plan].self, forKey: .plans)
        pro = try values.decodeIfPresent(Bool.self, forKey: .pro) ?? false
        maxMembers = try values.decodeIfPresent(Int.self, forKey: .maxMembers) ?? 6
    }
}

struct Member: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var handle: String
    var alien: Companion? = nil
}

extension Member {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        handle = try values.decode(String.self, forKey: .handle)
        // A kind this version can't draw falls back to a stand-in, not a crew that won't load.
        alien = try? values.decodeIfPresent(Companion.self, forKey: .alien)
    }
}

struct InviteInfo: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var expiresAt: String
}

struct CreatedInvite: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var token: String
    var expiresAt: String
}

struct TimeIntervalDTO: Codable, Equatable, Sendable, Hashable {
    var start: String
    var end: String
}

struct Grant: Equatable, Sendable {
    var intervals: [TimeIntervalDTO]
    var updatedAt: String?
}

extension Grant: Codable {
    enum CodingKeys: String, CodingKey {
        case intervals, updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        intervals = try container.decode([TimeIntervalDTO].self, forKey: .intervals)
        updatedAt = try CrewJSON.requiredNullable(String.self, from: container, forKey: .updatedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(intervals, forKey: .intervals)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

struct Overlap: Codable, Equatable, Sendable {
    var respondedCount: Int
    /// One per requested cell. Zero also covers "only one person".
    var counts: [Int]
}

struct OverlapBody: Encodable, Equatable {
    var cells: [TimeIntervalDTO]
}

struct SuggestionsResponse: Codable, Equatable, Sendable {
    var memberCount: Int
    var respondedCount: Int
    var slots: [Slot]
}

struct Slot: Codable, Equatable, Sendable, Hashable {
    var start: String
    var end: String
    var freeCount: Int
}

struct Plan: Equatable, Sendable, Identifiable {
    var id: String
    var crewId: String
    var start: String
    var end: String
    var state: String
    var options: [PlanOption]
    var myVoteId: String?
    var selectedOptionId: String?
    var myRsvp: String?
    var goingCount: Int
    var declinedCount: Int
    var freeCount: Int
}

extension Plan: Codable {
    enum CodingKeys: String, CodingKey {
        case id, crewId, start, end, state, options
        case myVoteId, selectedOptionId, myRsvp
        case goingCount, declinedCount, freeCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        crewId = try container.decode(String.self, forKey: .crewId)
        start = try container.decode(String.self, forKey: .start)
        end = try container.decode(String.self, forKey: .end)
        state = try container.decode(String.self, forKey: .state)
        options = try container.decode([PlanOption].self, forKey: .options)
        myVoteId = try CrewJSON.requiredNullable(String.self, from: container, forKey: .myVoteId)
        selectedOptionId = try CrewJSON.requiredNullable(String.self, from: container, forKey: .selectedOptionId)
        myRsvp = try CrewJSON.requiredNullable(String.self, from: container, forKey: .myRsvp)
        goingCount = try container.decode(Int.self, forKey: .goingCount)
        declinedCount = try container.decode(Int.self, forKey: .declinedCount)
        freeCount = try container.decode(Int.self, forKey: .freeCount)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(crewId, forKey: .crewId)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
        try container.encode(state, forKey: .state)
        try container.encode(options, forKey: .options)
        try container.encode(myVoteId, forKey: .myVoteId)
        try container.encode(selectedOptionId, forKey: .selectedOptionId)
        try container.encode(myRsvp, forKey: .myRsvp)
        try container.encode(goingCount, forKey: .goingCount)
        try container.encode(declinedCount, forKey: .declinedCount)
        try container.encode(freeCount, forKey: .freeCount)
    }
}

struct PlanOption: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var label: String
    var votes: Int
}

// MARK: - Request bodies

struct CreateCrewBody: Encodable, Equatable {
    var name: String
}

struct RedeemInviteBody: Encodable, Equatable {
    var token: String
}

struct AvailabilityBody: Encodable, Equatable {
    var intervals: [TimeIntervalDTO]
}

struct SuggestionsBody: Encodable, Equatable {
    var minutes: Int
}

struct CreatePlanBody: Encodable, Equatable {
    var start: String
    var minutes: Int
    var options: [String]
}

struct VoteBody: Encodable, Equatable {
    var optionId: String
}

struct ConfirmBody: Encodable, Equatable {
    var optionId: String
    var expectedFreeCount: Int
}

struct RSVPBody: Encodable, Equatable {
    var status: String
}

struct ReportBody: Encodable, Equatable {
    var userId: String
    var reason: String
}

struct BlockBody: Encodable, Equatable {
    var userId: String
}

struct EmptyJSONBody: Encodable, Equatable {}
