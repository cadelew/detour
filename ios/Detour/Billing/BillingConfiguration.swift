import Foundation

struct BillingConfiguration: Equatable, Sendable {
    var isEnabled: Bool
    var publicAPIKey: String?

    static let disabled = BillingConfiguration(isEnabled: false, publicAPIKey: nil)

    /// Live billing requires an explicit enable flag and a public SDK key. Missing or secret values stay disabled.
    var isActive: Bool {
        isEnabled && Self.isPublicSDKKey(publicAPIKey)
    }

    /// What the running app uses. Test runs stay offline so they never create RevenueCat customers.
    static func forApp(process: ProcessInfo = .processInfo) -> BillingConfiguration {
        let underTest = process.environment["XCTestConfigurationFilePath"] != nil
            || process.arguments.contains("-DetourAPIBaseURL")
        return underTest ? .disabled : load()
    }

    static func load(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        infoDictionary: [String: Any]? = Bundle.main.infoDictionary
    ) -> BillingConfiguration {
        let enabled = isTruthy(environment["DETOUR_REVENUECAT_ENABLED"])
            || isTruthy(infoDictionary?["DetourRevenueCatEnabled"])
        let key = sanitizedKey(environment["REVENUECAT_PUBLIC_API_KEY"])
            ?? sanitizedKey(infoDictionary?["RevenueCatPublicAPIKey"] as? String)
        return BillingConfiguration(isEnabled: enabled, publicAPIKey: key)
    }

    static func isPublicSDKKey(_ raw: String?) -> Bool {
        guard let key = sanitizedKey(raw) else { return false }
        let lowered = key.lowercased()
        if lowered.hasPrefix("sk_") || lowered.hasPrefix("dk_") {
            return false
        }
        return lowered.hasPrefix("appl_") || lowered.hasPrefix("test_")
    }

    private static func sanitizedKey(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("$(") { return nil }
        return trimmed
    }

    private static func isTruthy(_ raw: String?) -> Bool {
        guard let raw else { return false }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes":
            return true
        default:
            return false
        }
    }

    private static func isTruthy(_ raw: Any?) -> Bool {
        if let flag = raw as? Bool { return flag }
        if let number = raw as? NSNumber { return number.boolValue }
        return isTruthy(raw as? String)
    }
}
