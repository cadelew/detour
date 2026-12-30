import XCTest
@testable import Detour

final class OnboardingLogicTests: XCTestCase {
    func testWeeklyFitUsesOnlyEnteredNumbers() {
        XCTAssertNil(OnboardingLogic.weeklyQuestFit(reclaimedMinutes: 30, durationMinutes: 15, phoneMinutes: nil))
        XCTAssertEqual(OnboardingLogic.weeklyQuestFit(reclaimedMinutes: 30, durationMinutes: 15, phoneMinutes: 90), 14)
        XCTAssertEqual(OnboardingLogic.weeklyQuestFit(reclaimedMinutes: 200, durationMinutes: 30, phoneMinutes: 60), 14)
        XCTAssertEqual(OnboardingLogic.weeklyQuestFit(reclaimedMinutes: 10, durationMinutes: 60, phoneMinutes: 40), 1)
        XCTAssertEqual(OnboardingLogic.weeklyQuestFit(reclaimedMinutes: 0, durationMinutes: 15, phoneMinutes: 40), 0)
    }

    func testFreshDraftUsesDisclosedDefaultsAndPersonaHandle() {
        var draft = OnboardingDraft.fresh(route: .guided)
        draft.persona = .sam
        let profile = draft.makeProfile(handle: "sam")
        XCTAssertEqual(draft.route, .guided)
        XCTAssertEqual(profile.handle, "sam")
        XCTAssertEqual(profile.origin, "anywhere")
        XCTAssertEqual(profile.interests, ["outdoors", "culture", "creative"])
        XCTAssertEqual(profile.minutes, 60)
        XCTAssertTrue(profile.isComplete)
    }

    func testOnboardingRoutesAreGuidedAndQuickOnly() {
        XCTAssertEqual(OnboardingRoute.allCases, [.guided, .quick])
        XCTAssertEqual(OnboardingDraft.fresh(route: .quick).route, .quick)
    }

    func testReplayDraftStartsFromSavedPreferencesWithoutPhoneTime() {
        var profile = Profile.defaults
        profile.handle = "alex"
        profile.interests = ["food", "social", "sports"]
        profile.minutes = 30
        profile.origin = "campus"
        let draft = OnboardingDraft.from(profile: profile, route: .guided)
        XCTAssertEqual(draft.interests, ["food", "social", "sports"])
        XCTAssertEqual(draft.minutes, 30)
        XCTAssertEqual(draft.handle, "alex")
        XCTAssertNil(draft.phoneMinutes)
        XCTAssertEqual(draft.reclaimedMinutes, 0)
    }

    func testReclaimedMinutesNeverExceedEnteredPhoneTime() {
        var draft = OnboardingDraft.fresh()
        draft.setPhoneMinutes(40)
        draft.setReclaimedMinutes(90)
        XCTAssertEqual(draft.phoneMinutes, 40)
        XCTAssertEqual(draft.reclaimedMinutes, 40)
        draft.setPhoneMinutes(nil)
        XCTAssertNil(draft.phoneMinutes)
        XCTAssertEqual(draft.reclaimedMinutes, 0)
    }
}
