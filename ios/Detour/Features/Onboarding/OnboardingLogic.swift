import Foundation

enum OnboardingRoute: String, Equatable, Sendable, CaseIterable, Identifiable {
    case guided
    case quick

    var id: String { rawValue }

    var title: String {
        switch self {
        case .guided: return "Guided"
        case .quick: return "Quick"
        }
    }
}

enum StoryPage: Int, Equatable, Sendable, CaseIterable, Identifiable {
    case welcome = 0
    case problem
    case promise
    case time
    case payoff
    case cravings
    case launch

    var id: Int { rawValue }

    var progress: Double { Double(rawValue) }

    static var lastIndex: Int { launch.rawValue }
}

struct OnboardingDraft: Equatable, Sendable {
    var route: OnboardingRoute
    var interests: [String]
    var minutes: Int
    var budgetCents: Int
    var radiusM: Int
    var stepFree: Bool
    var handle: String
    var weeklyHours: Int?
    var adultAffirmed: Bool
    var persona: Persona

    static let weeklyHourChoices = [1, 2, 4, 6]
    static let fallbackWeeklyHours = 2

    static let disclosedDefaults = OnboardingDraft(
        route: .guided,
        interests: [],
        minutes: 60,
        budgetCents: Profile.defaults.budgetCents,
        radiusM: Profile.defaults.radiusM,
        stepFree: Profile.defaults.stepFree,
        handle: "",
        weeklyHours: nil,
        adultAffirmed: false,
        persona: .alex
    )

    static func fresh(route: OnboardingRoute = .guided) -> OnboardingDraft {
        var draft = disclosedDefaults
        draft.route = route
        if route == .quick {
            draft.interests = Profile.defaults.interests
            draft.minutes = Profile.defaults.minutes
        }
        return draft
    }

    static func from(profile: Profile, route: OnboardingRoute) -> OnboardingDraft {
        OnboardingDraft(
            route: route,
            interests: profile.uniqueInterests,
            minutes: Profile.minuteChoices.contains(profile.minutes) ? profile.minutes : Profile.defaults.minutes,
            budgetCents: profile.budgetCents,
            radiusM: profile.radiusM,
            stepFree: profile.stepFree,
            handle: profile.handle,
            weeklyHours: nil,
            adultAffirmed: true,
            persona: .alex
        )
    }

    var uniqueInterests: [String] {
        var seen = Set<String>()
        return interests.filter { seen.insert($0).inserted }
    }

    var canContinueInterests: Bool {
        (3...5).contains(uniqueInterests.count)
            && uniqueInterests.allSatisfy { Profile.interestChoices.contains($0) }
    }

    mutating func toggleInterest(_ value: String) {
        if let index = interests.firstIndex(of: value) {
            interests.remove(at: index)
        } else if uniqueInterests.count < 5 {
            interests.append(value)
        }
    }

    mutating func applySurpriseInterests(using pick: ([String]) -> [String] = StoryLogic.surpriseInterests) {
        interests = pick(Profile.interestChoices)
    }

    func resolvedWeeklyHours() -> Int {
        if let weeklyHours, Self.weeklyHourChoices.contains(weeklyHours) {
            return weeklyHours
        }
        return Self.fallbackWeeklyHours
    }

    func makeProfile(handle fallbackHandle: String, origin: String = Profile.portableOrigin) -> Profile {
        let resolvedHandle = handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fallbackHandle
            : handle
        let savedInterests = canContinueInterests ? uniqueInterests : Profile.defaults.interests
        return Profile(
            handle: resolvedHandle,
            interests: savedInterests,
            origin: origin,
            minutes: Profile.minuteChoices.contains(minutes) ? minutes : Profile.defaults.minutes,
            budgetCents: budgetCents,
            radiusM: radiusM,
            stepFree: stepFree
        ).replacingHandleWithNormalized()
    }
}

enum StoryLogic {
    static let cravingLabels: [String: String] = [
        "outdoors": "Fresh air",
        "social": "Time with friends",
        "food": "Good food",
        "creative": "Making things",
        "culture": "Art and culture",
        "sports": "Getting moving",
    ]

    static func canAdvance(from page: StoryPage, draft: OnboardingDraft) -> Bool {
        switch page {
        case .time:
            return draft.weeklyHours.map(OnboardingDraft.weeklyHourChoices.contains) ?? false
        case .cravings:
            return draft.canContinueInterests
        case .welcome, .problem, .promise, .payoff, .launch:
            return true
        }
    }

    static func page(for progress: Double) -> StoryPage {
        let index = min(max(Int(progress.rounded()), 0), StoryPage.lastIndex)
        return StoryPage(rawValue: index) ?? .welcome
    }

    static func clampedProgress(_ progress: Double) -> Double {
        min(max(progress, 0), Double(StoryPage.lastIndex))
    }

    /// Live drag value. Forward motion stops at the current page when that page still needs an answer.
    static func dragProgress(from start: Double, translation: Double, pageWidth: Double, draft: OnboardingDraft) -> Double {
        guard pageWidth > 0 else { return clampedProgress(start) }
        let proposed = clampedProgress(start - translation / pageWidth)
        let origin = page(for: start)
        if proposed > origin.progress, !canAdvance(from: origin, draft: draft) {
            let overflow = proposed - origin.progress
            return origin.progress + min(overflow, 0.18) * 0.35
        }
        return proposed
    }

    static func snapTarget(progress: Double, from start: Double, draft: OnboardingDraft) -> Double {
        let origin = page(for: start)
        let proposed = page(for: progress)
        if proposed.rawValue > origin.rawValue, !canAdvance(from: origin, draft: draft) {
            return origin.progress
        }
        if proposed.rawValue > origin.rawValue + 1 {
            return Double(origin.rawValue + 1)
        }
        if proposed.rawValue < origin.rawValue - 1 {
            return Double(origin.rawValue - 1)
        }
        return proposed.progress
    }

    static func payoffHours(weeklyHours: Int?) -> Int {
        let weekly = weeklyHours.flatMap { OnboardingDraft.weeklyHourChoices.contains($0) ? $0 : nil }
            ?? OnboardingDraft.fallbackWeeklyHours
        return weekly * 52
    }

    static func payoffDaysLine(weeklyHours: Int?) -> String {
        switch payoffHours(weeklyHours: weeklyHours) {
        case 52: return "Over 2 full days of adventures, laughs and firsts. Let's start with one."
        case 104: return "Over 4 full days of adventures, laughs and firsts. Let's start with one."
        case 208: return "Over 8 full days of adventures, laughs and firsts. Let's start with one."
        case 312: return "13 full days of adventures, laughs and firsts. Let's start with one."
        default: return "Over 4 full days of adventures, laughs and firsts. Let's start with one."
        }
    }

    static func durationPhrase(minutes: Int) -> String {
        switch minutes {
        case 15: return "15 minutes"
        case 30: return "30 minutes"
        case 120: return "2 hours"
        default: return "1 hour"
        }
    }

    static func mirrorLine(interests: [String], minutes: Int) -> String {
        var seen = Set<String>()
        let labels = interests.compactMap { interest -> String? in
            guard seen.insert(interest).inserted else { return nil }
            return cravingLabels[interest]
        }
        guard labels.count >= 3 else {
            return "We'll start you with a bit of everything. Change it anytime in Settings."
        }
        let lowered = labels.enumerated().map { index, label in
            index == 0 ? label : label.localizedLowercase
        }
        let joined: String
        if lowered.count == 1 {
            joined = lowered[0]
        } else if lowered.count == 2 {
            joined = "\(lowered[0]) and \(lowered[1])"
        } else {
            joined = lowered.dropLast().joined(separator: ", ") + " and " + (lowered.last ?? "")
        }
        return "\(joined), \(durationPhrase(minutes: minutes)) at a time."
    }

    static func surpriseInterests(from choices: [String] = Profile.interestChoices) -> [String] {
        Array(choices.shuffled().prefix(3))
    }

    static func isRendered(page: StoryPage, progress: Double) -> Bool {
        abs(page.progress - progress) < 1.5
    }
}

struct OnboardingCompletionStore: @unchecked Sendable {
    static let key = "detour.onboarding.completed.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var isCompleted: Bool {
        defaults.bool(forKey: Self.key)
    }

    func markCompleted() {
        defaults.set(true, forKey: Self.key)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
