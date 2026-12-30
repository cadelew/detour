import Foundation

struct HealthStatus: Codable, Equatable, Sendable {
    var ok: Bool
    var database: String
}

struct DevLoginRequest: Encodable, Equatable, Sendable {
    var persona: String
    var adult: Bool
}

struct DevLoginResponse: Decodable, Equatable, Sendable {
    var token: String
    var expiresAt: String
    var me: Me
}

struct EmptyBody: Encodable, Sendable {}

enum Persona: String, CaseIterable, Identifiable, Sendable {
    case alex
    case sam
    case jo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .alex: return "Alex"
        case .sam: return "Sam"
        case .jo: return "Jo"
        }
    }

    /// Persona `jo` is only two characters, so the default handle is padded to the 3–20 rule.
    var suggestedHandle: String {
        switch self {
        case .jo: return "jo_"
        case .alex, .sam: return rawValue
        }
    }
}
