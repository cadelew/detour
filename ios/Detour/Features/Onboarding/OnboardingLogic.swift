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
    case landing
    case alienName
    case alienReaction
    case name
    case greeting
    case guide
    case gettingToKnow
    case scroll
    case age
    case payoff
    case promise
    case reality
    case sideQuest
    case blocker
    case reflection
    case cravings
    case length
    case tinyDetour
    case found
    case pace
    case pledge

    var id: Int { rawValue }

    var progress: Double { Double(rawValue) }

    static var lastIndex: Int { pledge.rawValue }

    static var count: Int { allCases.count }

    /// Payoff and cravings sit on a dark scene; the rest use dark ink on a light wall.
    var usesDarkChrome: Bool {
        self == .payoff || self == .cravings
    }
}

enum ScrollBand: String, Equatable, Sendable, CaseIterable, Identifiable {
    case underOne
    case oneToTwo
    case threeToFour
    case fiveToSix
    case sevenPlus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .underOne: return "Under 1 hour"
        case .oneToTwo: return "1–2 hours"
        case .threeToFour: return "3–4 hours"
        case .fiveToSix: return "5–6 hours"
        case .sevenPlus: return "7+ hours"
        }
    }

    var dailyHours: Double {
        switch self {
        case .underOne: return 0.5
        case .oneToTwo: return 1.5
        case .threeToFour: return 3.5
        case .fiveToSix: return 5.5
        case .sevenPlus: return 8
        }
    }
}

enum AgeBand: String, Equatable, Sendable, CaseIterable, Identifiable {
    case eighteenToTwentyFour
    case twentyFiveToThirtyFour
    case thirtyFiveToFortyFour
    case fortyFiveToFiftyFour
    case fiftyFivePlus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eighteenToTwentyFour: return "18–24"
        case .twentyFiveToThirtyFour: return "25–34"
        case .thirtyFiveToFortyFour: return "35–44"
        case .fortyFiveToFiftyFour: return "45–54"
        case .fiftyFivePlus: return "55+"
        }
    }

    var midpointAge: Double {
        switch self {
        case .eighteenToTwentyFour: return 21
        case .twentyFiveToThirtyFour: return 30
        case .thirtyFiveToFortyFour: return 40
        case .fortyFiveToFiftyFour: return 50
        case .fiftyFivePlus: return 60
        }
    }
}

enum SideQuestHabit: String, Equatable, Sendable, CaseIterable, Identifiable {
    case always, sometimes, rarely

    var id: String { rawValue }

    var title: String {
        switch self {
        case .always: return "All the time"
        case .sometimes: return "Sometimes"
        case .rarely: return "Not really"
        }
    }
}

enum DetourBlocker: String, Equatable, Sendable, CaseIterable, Identifiable {
    case groupChat
    case tooTired
    case unknown
    case phone

    var id: String { rawValue }

    var title: String {
        switch self {
        case .groupChat: return "The group chat never decides"
        case .tooTired: return "I'm too tired to plan"
        case .unknown: return "I don't know what's out there"
        case .phone: return "I just end up on my phone"
        }
    }

    /// Short enough that any two read well back to back.
    var shortAnswer: String {
        switch self {
        case .groupChat: return "Start solo, bring friends later."
        case .tooTired: return "We'll do the planning."
        case .unknown: return "We'll bring the ideas."
        case .phone: return "Let your phone send you outside."
        }
    }
}

struct OnboardingDraft: Equatable, Sendable {
    var route: OnboardingRoute
    var interests: [String]
    var minutes: Int
    var budgetCents: Int
    var radiusM: Int
    var stepFree: Bool
    var handle: String
    var firstName: String
    var blockers: [DetourBlocker] = []
    var sideQuest: SideQuestHabit?
    /// "Not sure yet" keeps the default length.
    var minutesUnsure = false
    var scrollBand: ScrollBand?
    var ageBand: AgeBand?
    var adultAffirmed: Bool
    var persona: Persona
    /// Picked before the ship lands, so its lights can hint at who is inside.
    var companion = Companion.random()
    var arrived = false
    var find: TinyFind?
    var pace: DetourPace?
    var pledged = false

    static let fallbackScrollBand = ScrollBand.threeToFour
    static let fallbackAgeBand = AgeBand.twentyFiveToThirtyFour

    static let disclosedDefaults = OnboardingDraft(
        route: .guided,
        interests: [],
        minutes: 60,
        budgetCents: Profile.defaults.budgetCents,
        radiusM: Profile.defaults.radiusM,
        stepFree: Profile.defaults.stepFree,
        handle: "",
        firstName: "",
        scrollBand: nil,
        ageBand: nil,
        adultAffirmed: false,
        persona: .alex
    )

    static func fresh(route: OnboardingRoute = .guided) -> OnboardingDraft {
        var draft = disclosedDefaults
        draft.companion = .random()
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
            firstName: "",
            scrollBand: nil,
            ageBand: nil,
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

    static let blockerLimit = 2

    mutating func toggleBlocker(_ value: DetourBlocker) {
        if let index = blockers.firstIndex(of: value) {
            blockers.remove(at: index)
        } else if blockers.count < Self.blockerLimit {
            blockers.append(value)
        }
    }

    func resolvedScrollBand() -> ScrollBand {
        scrollBand ?? Self.fallbackScrollBand
    }

    func resolvedAgeBand() -> AgeBand {
        ageBand ?? Self.fallbackAgeBand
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
    static let lifeHorizon = 80.0
    static let firstNameLimit = 24

    static let cravingLabels: [String: String] = [
        "outdoors": "Fresh air",
        "social": "Time with friends",
        "food": "Good food",
        "creative": "Making things",
        "culture": "Art & culture",
        "sports": "Getting moving",
    ]

    static func canAdvance(from page: StoryPage, draft: OnboardingDraft) -> Bool {
        switch page {
        case .scroll:
            return draft.scrollBand != nil
        case .age:
            return draft.ageBand != nil
        case .blocker:
            return !draft.blockers.isEmpty
        case .cravings:
            return draft.canContinueInterests
        case .landing:
            return draft.arrived
        case .alienName:
            return !draft.companion.trimmedName.isEmpty && NameFilter.isAllowed(draft.companion.name)
        case .name:
            return NameFilter.isAllowed(draft.firstName)
        case .sideQuest:
            return draft.sideQuest != nil
        case .tinyDetour:
            return draft.find != nil
        case .pace:
            return draft.pace != nil
        case .pledge:
            return draft.pledged
        case .welcome, .alienReaction, .greeting, .guide, .gettingToKnow, .payoff, .promise, .reality, .reflection, .length, .found:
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

    /// Turns the page when the drag passes 25% or the predicted end passes 50%.
    static func snapTarget(
        progress: Double,
        predicted: Double,
        from start: Double,
        draft: OnboardingDraft
    ) -> Double {
        let origin = page(for: start)
        let delta = progress - origin.progress
        let predictedDelta = predicted - origin.progress
        let wantsForward = delta >= 0.25 || predictedDelta >= 0.5
        let wantsBack = delta <= -0.25 || predictedDelta <= -0.5
        if wantsForward, origin.rawValue < StoryPage.lastIndex {
            guard canAdvance(from: origin, draft: draft) else { return origin.progress }
            return Double(origin.rawValue + 1)
        }
        if wantsBack, origin.rawValue > 0 {
            return Double(origin.rawValue - 1)
        }
        return origin.progress
    }

    static func hoursPerYear(scroll: ScrollBand?) -> Int {
        let daily = (scroll ?? OnboardingDraft.fallbackScrollBand).dailyHours
        return Int((daily * 365).rounded())
    }

    static func daysPerYear(scroll: ScrollBand?) -> Int {
        let hours = Double(hoursPerYear(scroll: scroll))
        return max(1, Int((hours / 24).rounded()))
    }

    static func yearsLeft(age: AgeBand?) -> Double {
        max(lifeHorizon - (age ?? OnboardingDraft.fallbackAgeBand).midpointAge, 1)
    }

    static func yearsOfLife(scroll: ScrollBand?, age: AgeBand?) -> Double {
        let daily = (scroll ?? OnboardingDraft.fallbackScrollBand).dailyHours
        return yearsLeft(age: age) * daily / 24
    }

    /// Years always keep one decimal, including values under a year.
    static func lifeAmount(scroll: ScrollBand?, age: AgeBand?) -> (value: Double, unit: String) {
        let years = yearsOfLife(scroll: scroll, age: age)
        let rounded = (years * 10).rounded() / 10
        let unit = rounded == 1 ? "year in your life" : "years in your life"
        return (rounded, unit)
    }

    static func formattedHours(_ hours: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        return formatter.string(from: NSNumber(value: hours)) ?? "\(hours)"
    }

    static func formattedYears(_ years: Double) -> String {
        String(format: "%.1f", years)
    }

    static func sanitizedFirstName(_ raw: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > firstNameLimit else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: firstNameLimit)
        return String(collapsed[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func clippedFirstNameInput(_ raw: String) -> String {
        let stripped = raw.replacingOccurrences(of: "[\\n\\r\\t]", with: "", options: .regularExpression)
        guard stripped.count > firstNameLimit else { return stripped }
        let end = stripped.index(stripped.startIndex, offsetBy: firstNameLimit)
        return String(stripped[..<end])
    }

    static func displayFirstName(_ raw: String) -> String? {
        let name = sanitizedFirstName(raw)
        return name.isEmpty ? nil : name
    }

    static func welcomeBackHeadline(firstName: String) -> String {
        if let name = displayFirstName(firstName) {
            return "Welcome back, \(name)."
        }
        return "Welcome back."
    }

    static func reflectionLine(blockers: [DetourBlocker], firstName: String) -> String {
        let picked = DetourBlocker.allCases.filter(blockers.contains)
        let body: String
        switch picked.count {
        case 0:
            body = "We'll pick something. You just go."
        case 1:
            switch picked[0] {
            case .groupChat:
                body = "Then don't wait for the group chat. Start solo. Bring friends when they're ready."
            case .tooTired:
                body = "Then don't plan. We'll pick something. You just go."
            case .unknown:
                body = "You don't have to know. We'll bring the ideas to you."
            case .phone:
                body = "Then let's give your phone a better job. Open it, pick a detour, put it away."
            }
        default:
            body = picked.map(\.shortAnswer).joined(separator: " ")
        }
        guard let name = displayFirstName(firstName) else { return body }
        let rest = body.prefix(1).lowercased() + body.dropFirst()
        return "\(name), \(rest)"
    }

    static func greetingLine(firstName: String) -> String {
        guard let name = displayFirstName(firstName) else { return "Hi! Nice to meet you!" }
        return "Hi \(name), nice to meet you!"
    }

    static func foundLine(_ find: TinyFind?, companion: Companion) -> String {
        switch find {
        case .cup: return "A cup! \(companion.displayName) wants to live in it."
        case .clock: return "A clock! \(companion.displayName) can't read it."
        case .light: return "A light! \(companion.displayName) stared right at it."
        case .weird, nil: return "Weird! \(companion.displayName) has never been prouder."
        }
    }

    static func pledgeLine(pace: DetourPace?, companion: Companion) -> String {
        "I'll put my phone down and show \(companion.trimmedName.isEmpty ? "my alien" : companion.trimmedName) around \((pace ?? .weekly).promise)."
    }

    static func durationPhrase(minutes: Int) -> String {
        switch minutes {
        case 15: return "15\u{00A0}minutes"
        case 30: return "30\u{00A0}minutes"
        case 120: return "2\u{00A0}hours"
        default: return "1\u{00A0}hour"
        }
    }

    static func minutesLabel(_ minutes: Int) -> String {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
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
        let joined = lowered.dropLast().joined(separator: ", ") + " and " + (lowered.last ?? "")
        return "\(joined), \(durationPhrase(minutes: minutes)) at a time."
    }

    static func isRendered(page: StoryPage, progress: Double, destination: Double? = nil) -> Bool {
        if abs(page.progress - progress) < 1.6 { return true }
        if let destination, abs(page.progress - destination) < 1.6 { return true }
        return false
    }
}

struct OnboardingCompletionStore {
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

/// First name stays on this phone. It is never written into the profile payload.
struct FirstNameStore {
    static let key = "detour.onboarding.firstName.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var firstName: String {
        StoryLogic.sanitizedFirstName(defaults.string(forKey: Self.key) ?? "")
    }

    func save(_ raw: String) {
        let name = StoryLogic.sanitizedFirstName(raw)
        if name.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set(name, forKey: Self.key)
        }
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
