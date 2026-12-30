import Foundation

struct OK: Decodable, Equatable, Sendable {
    var ok: Bool
}

struct APIError: LocalizedError, Equatable, Sendable {
    var status: Int
    var code: String
    var message: String
    var retryAfter: Int?

    var errorDescription: String? { message }

    var isUnauthorized: Bool { status == 401 || code == "unauthorized" }
}

struct APIErrorEnvelope: Decodable, Equatable, Sendable {
    struct Body: Decodable, Equatable, Sendable {
        var code: String
        var message: String
    }

    var error: Body
}

enum TransportError: LocalizedError, Equatable {
    case offline
    case invalidResponse
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            return "The network is unavailable. Check the local API and try again."
        case .invalidResponse:
            return "The server returned an unreadable response."
        case .decoding(let detail):
            return "Could not read the server response. \(detail)"
        }
    }
}
