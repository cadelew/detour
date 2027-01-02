import Foundation
import UserNotifications

/// Identifiers the RevenueCat dashboard has to match.
enum PaywallCatalog {
    static let entitlementID = "detour_pro"
    static let standardOfferingID = "default"
    static let welcomeOfferingID = "welcome"
}

struct PaywallPlan: Equatable, Identifiable, Sendable {
    enum Term: Equatable, Sendable { case annual, monthly }

    var id: String
    var term: Term
    /// The amount billed each term, already localized by the store.
    var price: String
    var perMonth: String?
    /// `nil` when there is no trial, or this person has already used one.
    var trialDays: Int?
    var isWelcome: Bool

    var title: String {
        if isWelcome { return "Welcome year" }
        return term == .annual ? "Yearly" : "Monthly"
    }

    var billing: String { "\(price) per \(term == .annual ? "year" : "month")" }

    var actionTitle: String {
        trialDays.map { "Start my \($0) free days" } ?? "Subscribe for \(billing)"
    }

    var disclosure: String {
        let start = trialDays.map { "Free for \($0) days, then \(billing)." } ?? "\(billing)."
        return "\(start) Renews automatically until you cancel in your App Store settings."
    }
}

struct PaywallOffers: Equatable, Sendable {
    var standard: [PaywallPlan]
    var welcome: PaywallPlan?

    /// While the welcome deal runs it takes the place of the full-price year.
    func plans(welcomeActive: Bool) -> [PaywallPlan] {
        guard welcomeActive, let welcome else { return standard }
        return [welcome] + standard.filter { $0.term != .annual }
    }

    #if DEBUG
    /// Placeholder prices for looking at the screens without a store. Nothing can be bought with these.
    static let sample = PaywallOffers(
        standard: [
            PaywallPlan(id: "sample.annual", term: .annual, price: "$29.99", perMonth: "$2.50", trialDays: 7, isWelcome: false),
            PaywallPlan(id: "sample.monthly", term: .monthly, price: "$4.99", perMonth: nil, trialDays: nil, isWelcome: false)
        ],
        welcome: PaywallPlan(id: "sample.welcome", term: .annual, price: "$19.99", perMonth: "$1.67", trialDays: 7, isWelcome: true)
    )
    #endif
}

/// One 24-hour window per account, starting the first time the deal is shown. It never restarts.
/// Kept on this phone for now, so a reinstall would reset it; move the start date to the server before selling.
struct WelcomeDeal {
    static let length: TimeInterval = 24 * 60 * 60

    var defaults: UserDefaults = .standard

    private func key(_ userID: String) -> String { "detour.paywall.welcomeStart.\(userID.lowercased())" }

    func hasStarted(userID: String) -> Bool {
        defaults.object(forKey: key(userID)) != nil
    }

    func start(userID: String, now: Date = Date()) {
        guard !userID.isEmpty, !hasStarted(userID: userID) else { return }
        defaults.set(now, forKey: key(userID))
    }

    /// `nil` before the deal starts and after it ends.
    func end(userID: String, now: Date = Date()) -> Date? {
        guard let started = defaults.object(forKey: key(userID)) as? Date else { return nil }
        let end = started.addingTimeInterval(Self.length)
        // A clock set backwards must not stretch the window.
        guard now >= started, now < end else { return nil }
        return end
    }

    static func countdown(to end: Date, from now: Date) -> String {
        let seconds = max(0, Int(end.timeIntervalSince(now)))
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

/// One line of Free beside Pro.
struct PaywallRow: Equatable, Identifiable, Sendable {
    enum Value: Equatable, Sendable {
        case yes, no
        case count(Int)

        var spoken: String {
            switch self {
            case .yes: return "included"
            case .no: return "not included"
            case .count(let number): return "\(number)"
            }
        }
    }

    var title: String
    var free: Value
    var pro: Value

    var id: String { title }
    /// The whole row in one go, so VoiceOver never reads a bare number.
    var spoken: String { "\(title). Free: \(free.spoken). Pro: \(pro.spoken)." }

    static let all = [
        PaywallRow(title: "Quests and memories", free: .yes, pro: .yes),
        PaywallRow(title: "Friends and plans", free: .yes, pro: .yes),
        PaywallRow(title: "Crews", free: .count(CrewRules.freeCrews), pro: .count(CrewRules.maxCrews)),
        PaywallRow(title: "People per crew", free: .count(CrewRules.freeCrewSize), pro: .count(CrewRules.proCrewSize)),
        PaywallRow(title: "Classic coats", free: .yes, pro: .yes),
        PaywallRow(title: "Pro coats", free: .no, pro: .yes),
        PaywallRow(title: "Furniture", free: .no, pro: .yes),
        PaywallRow(title: "Den decorations", free: .no, pro: .yes),
        PaywallRow(title: "Monthly drop", free: .no, pro: .yes)
    ]
}

/// Where plans come from: the live store, or sample plans in a Debug run started with `-DetourPaywallPreview`.
@MainActor
enum PaywallStore {
    static var isPreview: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-DetourPaywallPreview")
        #else
        false
        #endif
    }

    /// Entry points stay hidden unless there is something to show.
    static var isOpen: Bool {
        isPreview || (BillingSession.shared.isLive && !BillingSession.shared.hasPro)
    }

    static func offers() async throws -> PaywallOffers {
        #if DEBUG
        if isPreview { return .sample }
        #endif
        return try await BillingSession.shared.offers()
    }
}

/// The reminder the trial timeline promises: two days before the first charge.
enum TrialReminder {
    static func fireDate(trialDays: Int, from start: Date) -> Date? {
        guard trialDays > 2 else { return nil }
        return start.addingTimeInterval(TimeInterval(trialDays - 2) * 86_400)
    }

    static func schedule(trialDays: Int, price: String) async {
        guard let date = fireDate(trialDays: trialDays, from: Date()) else { return }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your free trial ends in 2 days"
        content.body = "Detour Pro will then cost \(price). You can cancel in your App Store settings."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, date.timeIntervalSinceNow), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "detour.trial-reminder", content: content, trigger: trigger))
    }
}
