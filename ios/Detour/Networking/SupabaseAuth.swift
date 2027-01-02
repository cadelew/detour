import Foundation
import Security

/// Real accounts. Stays off until the app has both the project URL and its publishable key.
struct SupabaseConfig: Equatable, Sendable {
    var url: URL
    var publishableKey: String

    init?(url raw: String?, key: String?) {
        let key = (key ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host != nil,
              // A secret key must never ship inside the app.
              !key.isEmpty, !key.hasPrefix("$("), !key.hasPrefix("sb_secret_")
        else { return nil }
        self.url = url
        self.publishableKey = key
    }

    /// Test runs always use the local demo account.
    static func forApp(process: ProcessInfo = .processInfo) -> SupabaseConfig? {
        if process.environment["XCTestConfigurationFilePath"] != nil
            || process.arguments.contains("-DetourAPIBaseURL") {
            return nil
        }
        let info = Bundle.main.infoDictionary
        return SupabaseConfig(url: info?["DetourSupabaseURL"] as? String, key: info?["DetourSupabaseKey"] as? String)
    }
}

struct SupabaseTokens: Decodable, Equatable, Sendable {
    var access_token: String
    var refresh_token: String
    var expires_in: Double
}

struct SupabaseClient: Sendable {
    var config: SupabaseConfig
    var session: URLSession = .shared

    /// Emails a one-time code, creating the account the first time.
    func sendCode(to email: String) async throws {
        _ = try await post("otp", body: ["email": email, "create_user": true])
    }

    func verify(email: String, code: String) async throws -> SupabaseTokens {
        try decode(await post("verify", body: ["type": "email", "email": email, "token": code]))
    }

    func signInWithApple(identityToken: String, nonce: String) async throws -> SupabaseTokens {
        try decode(await post("token", query: "grant_type=id_token", body: [
            "provider": "apple", "id_token": identityToken, "nonce": nonce,
        ]))
    }

    func refresh(_ refreshToken: String) async throws -> SupabaseTokens {
        try decode(await post("token", query: "grant_type=refresh_token", body: ["refresh_token": refreshToken]))
    }

    func signOut(accessToken: String) async {
        _ = try? await post("logout", query: "scope=local", body: [:], bearer: accessToken)
    }

    func request(_ path: String, query: String? = nil, body: [String: Any], bearer: String? = nil) throws -> URLRequest {
        var components = URLComponents(url: config.url.appendingPathComponent("auth/v1/\(path)"), resolvingAgainstBaseURL: false)!
        components.query = query
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let bearer {
            request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func post(_ path: String, query: String? = nil, body: [String: Any], bearer: String? = nil) async throws -> Data {
        let (data, response) = try await session.data(for: request(path, query: query, body: body, bearer: bearer))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw APIError(status: status, code: "sign_in", message: Self.message(status: status))
        }
        return data
    }

    static func message(status: Int) -> String {
        switch status {
        case 429: return "Too many tries. Wait a minute."
        case 400, 401, 403, 422: return "That didn't work. Check it and try again."
        default: return "Sign-in is unavailable right now."
        }
    }

    private func decode(_ data: Data) throws -> SupabaseTokens {
        try JSONDecoder().decode(SupabaseTokens.self, from: data)
    }
}

/// The one thing kept between launches. It lives in the Keychain, never in preferences.
enum RefreshTokenStore {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "app.detour.supabase",
         kSecAttrAccount as String: "refresh"]
    }

    static func load() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String?) {
        SecItemDelete(query as CFDictionary)
        guard let token else { return }
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}
