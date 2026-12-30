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

enum GuidedStep: Int, Equatable, Sendable, CaseIterable {
    case interests
    case duration
    case reclaim
}

struct OnboardingDraft: Equatable, Sendable {
    var route: OnboardingRoute
    var interests: [String]
    var minutes: Int
    var budgetCents: Int
    var radiusM: Int
    var stepFree: Bool
    var handle: String
    /// Optional self-entered daily phone minutes. Never persisted.
    var phoneMinutes: Int?
    /// Minutes the person wants to reclaim. Clamped to `phoneMinutes` when that value exists.
    var reclaimedMinutes: Int
    var guidedStep: GuidedStep
    var adultAffirmed: Bool
    var persona: Persona

    static let disclosedDefaults = OnboardingDraft(
        route: .guided,
        interests: Profile.defaults.interests,
        minutes: Profile.defaults.minutes,
        budgetCents: Profile.defaults.budgetCents,
        radiusM: Profile.defaults.radiusM,
        stepFree: Profile.defaults.stepFree,
        handle: "",
        phoneMinutes: nil,
        reclaimedMinutes: 0,
        guidedStep: .interests,
        adultAffirmed: false,
        persona: .alex
    )

    static func fresh(route: OnboardingRoute = .guided) -> OnboardingDraft {
        var draft = disclosedDefaults
        draft.route = route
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
            phoneMinutes: nil,
            reclaimedMinutes: 0,
            guidedStep: .interests,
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

    mutating func setPhoneMinutes(_ value: Int?) {
        if let value {
            let clamped = min(max(value, 0), 24 * 60)
            phoneMinutes = clamped
            if reclaimedMinutes > clamped {
                reclaimedMinutes = clamped
            }
        } else {
            phoneMinutes = nil
            reclaimedMinutes = 0
        }
    }

    mutating func setReclaimedMinutes(_ value: Int) {
        let ceiling = phoneMinutes ?? 0
        reclaimedMinutes = min(max(value, 0), ceiling)
    }

    func makeProfile(handle fallbackHandle: String, origin: String = Profile.portableOrigin) -> Profile {
        let resolvedHandle = handle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fallbackHandle
            : handle
        return Profile(
            handle: resolvedHandle,
            interests: uniqueInterests.isEmpty ? Profile.defaults.interests : uniqueInterests,
            origin: origin,
            minutes: Profile.minuteChoices.contains(minutes) ? minutes : Profile.defaults.minutes,
            budgetCents: budgetCents,
            radiusM: radiusM,
            stepFree: stepFree
        ).replacingHandleWithNormalized()
    }
}

enum OnboardingLogic {
    /// `floor(7 × reclaimed / duration)` with reclaimed never exceeding the self-entered phone minutes.
    static func weeklyQuestFit(reclaimedMinutes: Int, durationMinutes: Int, phoneMinutes: Int?) -> Int? {
        guard let phoneMinutes, phoneMinutes > 0, durationMinutes > 0 else { return nil }
        let reclaimed = min(max(reclaimedMinutes, 0), phoneMinutes)
        guard reclaimed > 0 else { return 0 }
        return (7 * reclaimed) / durationMinutes
    }
}
