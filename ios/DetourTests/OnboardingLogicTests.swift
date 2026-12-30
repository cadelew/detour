import XCTest
@testable import Detour

final class OnboardingLogicTests: XCTestCase {
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "app.detour.onboarding.\(UUID().uuidString)"
    }

    override func tearDown() {
        if let suiteName {
            UserDefaults.standard.removePersistentDomain(forName: suiteName)
        }
        suiteName = nil
        super.tearDown()
    }

    func testCompletionStoreUsesInjectedDefaults() {
        let suite = UserDefaults(suiteName: suiteName)!
        let store = OnboardingCompletionStore(defaults: suite)
        XCTAssertFalse(store.isCompleted)
        store.markCompleted()
        XCTAssertTrue(store.isCompleted)
        store.clear()
        XCTAssertFalse(store.isCompleted)
    }
    func testPageOrderIsSevenScreens() {
        XCTAssertEqual(StoryPage.allCases.map(\.rawValue), [0, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(StoryLogic.page(for: 0), .welcome)
        XCTAssertEqual(StoryLogic.page(for: 6), .launch)
    }

    func testTimeAndCravingsGateForwardMotion() {
        var draft = OnboardingDraft.fresh()
        XCTAssertTrue(StoryLogic.canAdvance(from: .welcome, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .time, draft: draft))
        draft.weeklyHours = 2
        XCTAssertTrue(StoryLogic.canAdvance(from: .time, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .cravings, draft: draft))
        draft.interests = ["outdoors", "food", "social"]
        XCTAssertTrue(StoryLogic.canAdvance(from: .cravings, draft: draft))
    }

    func testSkipAndBackKeepAnswers() {
        var draft = OnboardingDraft.fresh()
        draft.weeklyHours = 4
        draft.minutes = 30
        draft.interests = ["culture", "creative", "sports"]
        XCTAssertEqual(StoryPage.launch.progress, 6)
        XCTAssertEqual(StoryLogic.page(for: 2), .promise)
        XCTAssertEqual(draft.weeklyHours, 4)
        XCTAssertEqual(draft.minutes, 30)
        XCTAssertEqual(draft.interests, ["culture", "creative", "sports"])
        XCTAssertTrue(draft.canContinueInterests)
    }

    func testFlickTurnsPageBeforeHalfway() {
        var draft = OnboardingDraft.fresh()
        draft.weeklyHours = 2
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 1.2, predicted: 1.3, from: 1, draft: draft),
            1
        )
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 1.26, predicted: 1.3, from: 1, draft: draft),
            2
        )
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 1.1, predicted: 1.6, from: 1, draft: draft),
            2
        )
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 1.8, predicted: 1.4, from: 2, draft: draft),
            1
        )
    }

    func testPayoffMathForAllFourAnswers() {
        XCTAssertEqual(StoryLogic.payoffHours(weeklyHours: 1), 52)
        XCTAssertEqual(StoryLogic.payoffHours(weeklyHours: 2), 104)
        XCTAssertEqual(StoryLogic.payoffHours(weeklyHours: 4), 208)
        XCTAssertEqual(StoryLogic.payoffHours(weeklyHours: 6), 312)
        XCTAssertEqual(StoryLogic.payoffHours(weeklyHours: nil), 104)
        XCTAssertTrue(StoryLogic.payoffDaysLine(weeklyHours: 1).hasPrefix("Over 2 full days"))
        XCTAssertTrue(StoryLogic.payoffDaysLine(weeklyHours: 2).hasPrefix("Over 4 full days"))
        XCTAssertTrue(StoryLogic.payoffDaysLine(weeklyHours: 4).hasPrefix("Over 8 full days"))
        XCTAssertTrue(StoryLogic.payoffDaysLine(weeklyHours: 6).hasPrefix("13 full days"))
    }

    func testMirrorLineCapitalizesFirstLabelOnly() {
        let line = StoryLogic.mirrorLine(
            interests: ["outdoors", "food", "social"],
            minutes: 60
        )
        XCTAssertEqual(line, "Fresh air, good food and time with friends, 1\u{00A0}hour at a time.")
    }

    func testMirrorLineAfterSkipWithoutThreePicks() {
        XCTAssertEqual(
            StoryLogic.mirrorLine(interests: ["food"], minutes: 60),
            "We'll start you with a bit of everything. Change it anytime in Settings."
        )
    }

    func testFallbackInterestsWhenFewerThanThree() {
        var draft = OnboardingDraft.fresh()
        draft.interests = ["food"]
        let profile = draft.makeProfile(handle: "alex")
        XCTAssertEqual(profile.interests, Profile.defaults.interests)
        XCTAssertTrue(profile.isComplete)
    }

    func testFivePickLimit() {
        var draft = OnboardingDraft.fresh()
        for interest in Profile.interestChoices {
            draft.toggleInterest(interest)
        }
        XCTAssertEqual(draft.uniqueInterests.count, 5)
        XCTAssertFalse(draft.interests.contains("sports"))
    }

    func testReplayDraftStartsFromSavedPreferences() {
        var profile = Profile.defaults
        profile.handle = "alex"
        profile.interests = ["food", "social", "sports"]
        profile.minutes = 30
        profile.origin = "campus"
        let draft = OnboardingDraft.from(profile: profile, route: .guided)
        XCTAssertEqual(draft.interests, ["food", "social", "sports"])
        XCTAssertEqual(draft.minutes, 30)
        XCTAssertEqual(draft.handle, "alex")
        XCTAssertNil(draft.weeklyHours)
    }

    func testFreshDraftStartsEmpty() {
        let draft = OnboardingDraft.fresh()
        XCTAssertTrue(draft.interests.isEmpty)
        XCTAssertNil(draft.weeklyHours)
        XCTAssertEqual(draft.minutes, 60)
    }

    func testForwardDragResistsWhenAnswerMissing() {
        let draft = OnboardingDraft.fresh()
        let dragged = StoryLogic.dragProgress(from: 3, translation: -200, pageWidth: 400, draft: draft)
        XCTAssertLessThan(dragged, 3.2)
        XCTAssertEqual(StoryLogic.snapTarget(progress: dragged, predicted: dragged, from: 3, draft: draft), 3)
    }

    func testOnboardingRoutesAreGuidedAndQuickOnly() {
        XCTAssertEqual(OnboardingRoute.allCases, [.guided, .quick])
        XCTAssertEqual(OnboardingDraft.fresh(route: .quick).route, .quick)
    }
}
