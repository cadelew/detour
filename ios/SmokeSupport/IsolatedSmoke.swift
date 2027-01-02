import Foundation
import XCTest

enum IsolatedSmoke {
    /// Set TEST_RUNNER_DETOUR_SMOKE_PORT when another checkout's server holds 18787.
    static let port = ProcessInfo.processInfo.environment["DETOUR_SMOKE_PORT"].flatMap { Int($0) } ?? 18787
    static let marker = "isolated-pglite"
    static let header = "X-Detour-Smoke"
    static let baseURL = URL(string: "http://127.0.0.1:\(port)/v1")!
    static let launchArgument = "-DetourAPIBaseURL"

    static func skipUnlessReady() async throws {
        guard await isReady() else {
            throw XCTSkip("Isolated smoke server is not running on 127.0.0.1:\(port) with marker isolated-pglite.")
        }
    }

    static func isReady() async -> Bool {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/health")!)
        request.httpMethod = "GET"
        request.timeoutInterval = 2
        request.setValue("anywhere", forHTTPHeaderField: "X-Detour-Catalog")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return false
            }
            let markerValue = http.value(forHTTPHeaderField: header)
            guard markerValue == marker else {
                return false
            }
            let health = try JSONDecoder().decode(SmokeHealth.self, from: data)
            return health.ok && health.database == "embedded"
        } catch {
            return false
        }
    }

    static func resetPersonas() async throws {
        try await skipUnlessReady()
        for persona in ["alex", "sam", "jo"] {
            try await deletePersonaIfPresent(persona)
        }
    }

    private static func deletePersonaIfPresent(_ persona: String) async throws {
        var login = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/dev/login")!)
        login.httpMethod = "POST"
        login.setValue("application/json", forHTTPHeaderField: "Content-Type")
        login.setValue("anywhere", forHTTPHeaderField: "X-Detour-Catalog")
        login.httpBody = try JSONSerialization.data(withJSONObject: ["persona": persona, "adult": true])
        let (data, response) = try await URLSession.shared.data(for: login)
        try requireIsolatedMarker(response)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw IsolatedSmokeError.unexpectedStatus
        }
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let token = object?["token"] as? String else {
            throw IsolatedSmokeError.missingToken
        }

        var delete = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/account")!)
        delete.httpMethod = "DELETE"
        delete.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        delete.setValue("anywhere", forHTTPHeaderField: "X-Detour-Catalog")
        let (_, deleteResponse) = try await URLSession.shared.data(for: delete)
        try requireIsolatedMarker(deleteResponse)
        guard let deleteHTTP = deleteResponse as? HTTPURLResponse, deleteHTTP.statusCode == 200 else {
            throw IsolatedSmokeError.unexpectedStatus
        }
    }

    private static func requireIsolatedMarker(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse,
              http.value(forHTTPHeaderField: header) == marker
        else {
            throw IsolatedSmokeError.missingMarker
        }
    }
}

private struct SmokeHealth: Decodable {
    var ok: Bool
    var database: String
}

private enum IsolatedSmokeError: Error {
    case missingMarker
    case missingToken
    case unexpectedStatus
}
