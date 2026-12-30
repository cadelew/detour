import Foundation

enum BillingIdentity {
    /// Accepts only a stable Detour user UUID. Persona names, emails, and anonymous RevenueCat IDs are rejected.
    static func authenticatedUserID(from raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard !trimmed.contains("/") else { return nil }
        guard !trimmed.lowercased().hasPrefix("$rcanonymousid:") else { return nil }
        guard let uuid = UUID(uuidString: trimmed) else { return nil }
        return uuid.uuidString.lowercased()
    }
}
