import Foundation

enum CrewAPI {
    static func list(api: APIClient) async throws -> CrewListResponse {
        try await api.send("GET", "/crews")
    }

    static func create(api: APIClient, name: String) async throws -> Crew {
        try await api.send("POST", "/crews", body: CreateCrewBody(name: name))
    }

    static func get(api: APIClient, id: String) async throws -> Crew {
        try await api.send("GET", "/crews/\(id)")
    }

    static func leave(api: APIClient, crewId: String) async throws -> OK {
        try await api.send("DELETE", "/crews/\(crewId)/membership")
    }

    static func removeMember(api: APIClient, crewId: String, userId: String) async throws -> OK {
        try await api.send("DELETE", "/crews/\(crewId)/members/\(userId)")
    }

    static func createInvite(api: APIClient, crewId: String) async throws -> CreatedInvite {
        try await api.send("POST", "/crews/\(crewId)/invites", body: EmptyJSONBody())
    }

    static func revokeInvite(api: APIClient, crewId: String, inviteId: String) async throws -> OK {
        try await api.send("DELETE", "/crews/\(crewId)/invites/\(inviteId)")
    }

    static func redeem(api: APIClient, token: String) async throws -> Crew {
        try await api.send("POST", "/invites/redeem", body: RedeemInviteBody(token: token))
    }

    static func availability(api: APIClient, crewId: String) async throws -> Grant {
        try await api.send("GET", "/crews/\(crewId)/availability")
    }

    static func putAvailability(
        api: APIClient,
        crewId: String,
        intervals: [TimeIntervalDTO]
    ) async throws -> Grant {
        try await api.send(
            "PUT",
            "/crews/\(crewId)/availability",
            body: AvailabilityBody(intervals: intervals)
        )
    }

    static func revokeAvailability(api: APIClient, crewId: String) async throws -> OK {
        try await api.send("DELETE", "/crews/\(crewId)/availability")
    }

    static func overlap(api: APIClient, crewId: String, cells: [TimeIntervalDTO]) async throws -> Overlap {
        try await api.send("POST", "/crews/\(crewId)/availability/overlap", body: OverlapBody(cells: cells))
    }

    static func suggestions(
        api: APIClient,
        crewId: String,
        minutes: Int
    ) async throws -> SuggestionsResponse {
        try await api.send(
            "POST",
            "/crews/\(crewId)/availability/suggestions",
            body: SuggestionsBody(minutes: minutes)
        )
    }

    static func createPlan(
        api: APIClient,
        crewId: String,
        start: String,
        minutes: Int,
        options: [String]
    ) async throws -> Plan {
        try await api.send(
            "POST",
            "/crews/\(crewId)/plans",
            body: CreatePlanBody(start: start, minutes: minutes, options: options)
        )
    }

    static func vote(api: APIClient, planId: String, optionId: String) async throws -> Plan {
        try await api.send("PUT", "/plans/\(planId)/vote", body: VoteBody(optionId: optionId))
    }

    static func confirm(
        api: APIClient,
        planId: String,
        optionId: String,
        expectedFreeCount: Int
    ) async throws -> Plan {
        try await api.send(
            "POST",
            "/plans/\(planId)/confirm",
            body: ConfirmBody(optionId: optionId, expectedFreeCount: expectedFreeCount)
        )
    }

    static func rsvp(api: APIClient, planId: String, status: String) async throws -> Plan {
        try await api.send("PUT", "/plans/\(planId)/rsvp", body: RSVPBody(status: status))
    }

    static func report(api: APIClient, userId: String, reason: String) async throws -> OK {
        try await api.send("POST", "/reports", body: ReportBody(userId: userId, reason: reason))
    }

    static func block(api: APIClient, userId: String) async throws -> OK {
        try await api.send("POST", "/blocks", body: BlockBody(userId: userId))
    }
}
