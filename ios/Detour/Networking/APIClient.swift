import Foundation

final class APIClient: @unchecked Sendable {
    static let simulatorDebugBaseURL = URL(string: "http://127.0.0.1:8787/v1")!

    private let lock = NSLock()
    private let session: URLSession
    private let baseURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var token: String?
    private var unauthorizedHandler: (@Sendable () -> Void)?

    init(baseURL: URL = APIClient.resolvedBaseURL(), session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 30
            configuration.httpCookieAcceptPolicy = .never
            configuration.httpShouldSetCookies = false
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: configuration)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        self.encoder = encoder
        self.decoder = JSONDecoder()
    }

    static let isolatedSmokeBaseURL = URL(string: "http://127.0.0.1:18787/v1")!
    static let catalogHeaderName = "X-Detour-Catalog"
    static let catalogHeaderValue = "anywhere"
    /// Streak days follow the phone's calendar, so the server needs its zone.
    static let timezoneHeaderName = "X-Detour-Timezone"

    static func resolvedBaseURL() -> URL {
        #if DEBUG && targetEnvironment(simulator)
        if let override = debugLaunchOverride() {
            return override
        }
        return simulatorDebugBaseURL
        #else
        return hostedBaseURL(Bundle.main.infoDictionary?["DetourAPIURL"] as? String) ?? simulatorDebugBaseURL
        #endif
    }

    /// The live server, such as https://api.example.com/v1. Only HTTPS counts.
    static func hostedBaseURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    var isSecure: Bool { baseURL.scheme == "https" }

    static func debugLaunchOverride() -> URL? {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-DetourAPIBaseURL"),
              args.indices.contains(index + 1),
              let url = URL(string: args[index + 1]),
              url.scheme == "http",
              url.host == "127.0.0.1",
              // The spare ports are for when another checkout's server holds 18787.
              (18787...18789).contains(url.port ?? 0),
              url.path == "/v1"
        else {
            return nil
        }
        return url
        #else
        return nil
        #endif
    }

    var hasToken: Bool {
        lock.lock()
        defer { lock.unlock() }
        return token != nil
    }

    func setToken(_ value: String?) {
        lock.lock()
        token = value
        lock.unlock()
    }

    func setUnauthorizedHandler(_ handler: (@Sendable () -> Void)?) {
        lock.lock()
        unauthorizedHandler = handler
        lock.unlock()
    }

    func send<Response: Decodable>(
        _ method: String,
        _ path: String,
        body: (any Encodable)? = nil,
        key: String? = nil
    ) async throws -> Response {
        let request = try makeRequest(method: method, path: path, body: body, key: key)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw mapTransport(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw TransportError.invalidResponse
        }
        if http.statusCode == 401 {
            clearIdentityAfterUnauthorized()
        }
        if http.statusCode == 200 {
            do {
                return try decoder.decode(Response.self, from: data)
            } catch {
                throw TransportError.decoding(error.localizedDescription)
            }
        }
        throw decodeAPIError(status: http.statusCode, data: data, headers: http)
    }

    private func makeRequest(
        method: String,
        path: String,
        body: (any Encodable)?,
        key: String?
    ) throws -> URLRequest {
        let normalizedMethod = method.uppercased()
        guard path.hasPrefix("/") else {
            throw APIError(status: 400, code: "invalid", message: "Request path must start with /.")
        }
        guard let url = Self.join(baseURL: baseURL, path: path) else {
            throw APIError(status: 400, code: "invalid", message: "Request path is invalid.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = normalizedMethod
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.catalogHeaderValue, forHTTPHeaderField: Self.catalogHeaderName)
        request.setValue(TimeZone.current.identifier, forHTTPHeaderField: Self.timezoneHeaderName)
        if let token = currentToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let key, !key.isEmpty {
            request.setValue(key, forHTTPHeaderField: "Idempotency-Key")
        }
        let allowsBody = normalizedMethod == "POST" || normalizedMethod == "PUT" || normalizedMethod == "PATCH"
        if allowsBody {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let body {
                request.httpBody = try encodeBody(body)
            } else if normalizedMethod == "POST" || normalizedMethod == "PUT" {
                request.httpBody = Data("{}".utf8)
            }
        }
        return request
    }

    private func encodeBody(_ body: any Encodable) throws -> Data {
        try encoder.encode(AnyEncodable(body))
    }

    static func join(baseURL: URL, path: String) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        let suffix = path.hasPrefix("/") ? path : "/\(path)"
        // Anything after a ? is the query. Left in the path, it would be escaped and never match a route.
        let parts = suffix.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        components.path = basePath + parts[0]
        components.query = parts.count > 1 ? String(parts[1]) : nil
        components.fragment = nil
        return components.url
    }

    private func currentToken() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    private func clearIdentityAfterUnauthorized() {
        lock.lock()
        token = nil
        let handler = unauthorizedHandler
        lock.unlock()
        handler?()
    }

    private func decodeAPIError(status: Int, data: Data, headers: HTTPURLResponse) -> APIError {
        let retryAfter = headers.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
        if let envelope = try? decoder.decode(APIErrorEnvelope.self, from: data) {
            return APIError(
                status: status,
                code: envelope.error.code,
                message: envelope.error.message,
                retryAfter: retryAfter
            )
        }
        return APIError(
            status: status,
            code: fallbackCode(for: status),
            message: fallbackMessage(for: status),
            retryAfter: retryAfter
        )
    }

    private func fallbackCode(for status: Int) -> String {
        switch status {
        case 400: return "bad_json"
        case 401: return "unauthorized"
        case 403: return "forbidden"
        case 404: return "not_found"
        case 409: return "unavailable"
        case 410: return "expired"
        case 422: return "invalid"
        case 429: return "rate_limited"
        case 503: return "unconfigured"
        default: return "internal"
        }
    }

    private func fallbackMessage(for status: Int) -> String {
        switch status {
        case 401: return "Sign in again to continue."
        case 429: return "Too many requests. Wait and try again."
        case 503: return "This service is not configured."
        default: return "The request failed."
        }
    }

    private func mapTransport(_ error: Error) -> Error {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet,
                 NSURLErrorNetworkConnectionLost,
                 NSURLErrorCannotConnectToHost,
                 NSURLErrorTimedOut,
                 NSURLErrorCannotFindHost,
                 NSURLErrorDNSLookupFailed:
                return TransportError.offline
            default:
                break
            }
        }
        return error
    }
}

private struct AnyEncodable: Encodable {
    private let encodeClosure: (Encoder) throws -> Void

    init(_ value: any Encodable) {
        encodeClosure = { encoder in
            try value.encode(to: encoder)
        }
    }

    func encode(to encoder: Encoder) throws {
        try encodeClosure(encoder)
    }
}
