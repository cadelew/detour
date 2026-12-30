import Foundation

enum PersonalAPI {
    static func today(_ api: APIClient) async throws -> TodayFeed {
        try await api.send("GET", "/today")
    }

    static func quests(_ api: APIClient) async throws -> QuestCatalog {
        try await api.send("GET", "/quests")
    }

    static func quest(_ api: APIClient, id: String) async throws -> Quest {
        try await api.send("GET", "/quests/\(id)")
    }

    static func accept(_ api: APIClient, questId: String, key: String) async throws -> QuestSession {
        try await api.send("POST", "/quests/\(questId)/accept", body: EmptyBody(), key: key)
    }

    static func abandon(_ api: APIClient, sessionId: String) async throws {
        let _: OK = try await api.send("DELETE", "/sessions/\(sessionId)")
    }

    static func complete(_ api: APIClient, sessionId: String) async throws -> CompleteOutcome {
        try await api.send("POST", "/sessions/\(sessionId)/complete", body: CompleteBody(method: "self"))
    }

    static func memories(_ api: APIClient) async throws -> MemoryJournal {
        try await api.send("GET", "/memories")
    }

    static func recap(_ api: APIClient) async throws -> RecapSummary {
        try await api.send("GET", "/recap")
    }
}

enum PersonalFailure {
    static func message(for error: Error) -> String {
        if let api = error as? APIError {
            return api.message
        }
        if let transport = error as? TransportError {
            return transport.errorDescription ?? "The request failed. Try again."
        }
        if let url = error as? URLError {
            switch url.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut,
                 .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                return "Can't reach Detour. Check the local server and try again."
            default:
                return "The request failed. Try again."
            }
        }
        if error is DecodingError {
            return "Detour sent a response this app couldn't read."
        }
        return error.localizedDescription
    }

    static func isUnavailable(_ error: Error) -> Bool {
        guard let api = error as? APIError else { return false }
        return api.status == 409 && (api.code == "unavailable" || api.code == "closed")
    }

    static func isActiveSession(_ error: Error) -> Bool {
        guard let api = error as? APIError else { return false }
        return api.status == 409 && api.code == "active_session"
    }

    static func isExpired(_ error: Error) -> Bool {
        guard let api = error as? APIError else { return false }
        return api.status == 410 && api.code == "expired"
    }

    static func isBlocked(_ error: Error) -> Bool {
        guard let api = error as? APIError else { return false }
        return api.status == 403 && (api.code == "blocked" || api.code == "forbidden")
    }
}
