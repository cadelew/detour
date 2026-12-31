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

    func testFirstNameStoreKeepsASanitizedNameOnDevice() {
        let suite = UserDefaults(suiteName: suiteName)!
        let store = FirstNameStore(defaults: suite)
        XCTAssertEqual(store.firstName, "")
        store.save("  Caden   Lewis  ")
        XCTAssertEqual(store.firstName, "Caden Lewis")
        store.save("   ")
        XCTAssertEqual(store.firstName, "")
        store.save("Riley")
        store.clear()
        XCTAssertEqual(store.firstName, "")
    }

    func testStoryLandsNamesThenAsksQuestions() {
        XCTAssertEqual(StoryPage.allCases, [
            .welcome, .landing, .alienName, .name, .guide,
            .scroll, .age, .payoff, .promise, .blocker, .reflection, .cravings, .length,
            .tinyDetour, .found, .pace, .pledge, .launch,
        ])
        XCTAssertEqual(StoryPage.allCases.map(\.rawValue), Array(0..<StoryPage.count))
        XCTAssertEqual(StoryLogic.page(for: 0), .welcome)
        XCTAssertEqual(StoryLogic.page(for: 99), .launch)
        XCTAssertEqual(StoryPage.allCases.filter(\.usesDarkChrome), [.payoff, .cravings])
    }

    func testAlienStepsGateForwardMotion() {
        var draft = OnboardingDraft.fresh()
        XCTAssertFalse(StoryLogic.canAdvance(from: .landing, draft: draft))
        draft.arrived = true
        XCTAssertTrue(StoryLogic.canAdvance(from: .landing, draft: draft))
        draft.companion.name = "   "
        XCTAssertFalse(StoryLogic.canAdvance(from: .alienName, draft: draft))
        draft.companion.name = "Pip"
        XCTAssertTrue(StoryLogic.canAdvance(from: .alienName, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .tinyDetour, draft: draft))
        draft.find = .cup
        XCTAssertTrue(StoryLogic.canAdvance(from: .tinyDetour, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .pace, draft: draft))
        draft.pace = .often
        XCTAssertTrue(StoryLogic.canAdvance(from: .pace, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .pledge, draft: draft))
        draft.pledged = true
        XCTAssertTrue(StoryLogic.canAdvance(from: .pledge, draft: draft))
        XCTAssertEqual(StoryLogic.pledgeLine(pace: .often, companion: draft.companion), "I'll put my phone down and show Pip around a few times a week.")
    }

    func testCompanionStoreKeepsYourAlienAndNamesASkippedOne() {
        let store = CompanionStore(defaults: UserDefaults(suiteName: suiteName)!)
        XCTAssertNil(store.companion)
        store.save(Companion(alien: .noodle, coat: .grape, name: "  Sir   Pip "))
        XCTAssertEqual(store.companion, Companion(alien: .noodle, coat: .grape, name: "Sir Pip"))
        store.save(Companion(alien: .sunny, coat: .original, name: " "))
        XCTAssertTrue(Companion.suggestions.contains(store.companion?.name ?? ""))
        store.clear()
        XCTAssertNil(store.companion)
    }

    @MainActor
    func testReplayKeepsTheAlienThatLanded() {
        let suite = UserDefaults(suiteName: suiteName)!
        let app = AppModel(defaults: suite)
        app.onboardingDraft.companion = Companion(alien: .oneEye, coat: .moss, name: "Pip")
        app.rememberIntro()
        app.renameCompanion("Mort")
        app.renameCompanion("  ")
        app.prepareIntroReplay()
        XCTAssertTrue(app.onboardingDraft.arrived)
        XCTAssertEqual(app.onboardingDraft.companion, Companion(alien: .oneEye, coat: .moss, name: "Mort"))
        XCTAssertEqual(AppModel(defaults: suite).companion?.name, "Mort")
    }

    func testScrollAgeBlockerAndCravingsGateForwardMotion() {
        var draft = OnboardingDraft.fresh()
        XCTAssertTrue(StoryLogic.canAdvance(from: .welcome, draft: draft))
        XCTAssertTrue(StoryLogic.canAdvance(from: .name, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .scroll, draft: draft))
        draft.scrollBand = .oneToTwo
        XCTAssertTrue(StoryLogic.canAdvance(from: .scroll, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .age, draft: draft))
        draft.ageBand = .twentyFiveToThirtyFour
        XCTAssertTrue(StoryLogic.canAdvance(from: .age, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .blocker, draft: draft))
        draft.blocker = .tooTired
        XCTAssertTrue(StoryLogic.canAdvance(from: .blocker, draft: draft))
        XCTAssertFalse(StoryLogic.canAdvance(from: .cravings, draft: draft))
        draft.interests = ["outdoors", "food", "social"]
        XCTAssertTrue(StoryLogic.canAdvance(from: .cravings, draft: draft))
        XCTAssertTrue(StoryLogic.canAdvance(from: .length, draft: draft))
    }

    func testSkipAndBackKeepAnswers() {
        var draft = OnboardingDraft.fresh()
        draft.firstName = "Caden"
        draft.scrollBand = .fiveToSix
        draft.ageBand = .eighteenToTwentyFour
        draft.blocker = .phone
        draft.minutes = 30
        draft.interests = ["culture", "creative", "sports"]
        XCTAssertEqual(draft.firstName, "Caden")
        XCTAssertEqual(draft.scrollBand, .fiveToSix)
        XCTAssertEqual(draft.ageBand, .eighteenToTwentyFour)
        XCTAssertEqual(draft.blocker, .phone)
        XCTAssertEqual(draft.minutes, 30)
        XCTAssertEqual(draft.interests, ["culture", "creative", "sports"])
        XCTAssertTrue(draft.canContinueInterests)
    }

    func testSkipFallbacksUseAGeneralSample() {
        let draft = OnboardingDraft.fresh()
        XCTAssertNil(StoryLogic.displayFirstName(draft.firstName))
        XCTAssertEqual(draft.minutes, 60)
        XCTAssertEqual(StoryLogic.sampleHeadline(firstName: draft.firstName, isReplay: false), "Here's one for you.")
        XCTAssertEqual(StoryLogic.sampleDetour(for: draft).title, "Three outdoor sits")
        XCTAssertEqual(StoryLogic.reflectionLine(blocker: draft.blocker, firstName: draft.firstName), "We'll pick something. You just go.")
    }

    func testFlickTurnsPageBeforeHalfway() {
        var draft = OnboardingDraft.fresh()
        draft.scrollBand = .oneToTwo
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 5.2, predicted: 5.3, from: 5, draft: draft),
            5
        )
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 5.26, predicted: 5.3, from: 5, draft: draft),
            6
        )
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 5.1, predicted: 5.6, from: 5, draft: draft),
            6
        )
        XCTAssertEqual(
            StoryLogic.snapTarget(progress: 5.8, predicted: 5.4, from: 6, draft: draft),
            5
        )
    }

    func testPayoffMathUsesScrollAndAgeBands() {
        XCTAssertEqual(StoryLogic.daysPerYear(scroll: .underOne), 8)
        XCTAssertEqual(StoryLogic.daysPerYear(scroll: .oneToTwo), 23)
        XCTAssertEqual(StoryLogic.daysPerYear(scroll: .threeToFour), 53)
        XCTAssertEqual(StoryLogic.daysPerYear(scroll: .fiveToSix), 84)
        XCTAssertEqual(StoryLogic.daysPerYear(scroll: .sevenPlus), 122)
        XCTAssertEqual(StoryLogic.daysPerYear(scroll: nil), 53)
        XCTAssertEqual(StoryLogic.hoursPerYear(scroll: .threeToFour), 1278)
        XCTAssertEqual(StoryLogic.yearsOfLife(scroll: .threeToFour, age: .twentyFiveToThirtyFour), 50 * 3.5 / 24, accuracy: 0.001)
        XCTAssertEqual(StoryLogic.lifeAmount(scroll: .threeToFour, age: .twentyFiveToThirtyFour).value, 7.3, accuracy: 0.001)
        XCTAssertEqual(StoryLogic.lifeAmount(scroll: .threeToFour, age: .twentyFiveToThirtyFour).unit, "years in your life")
        XCTAssertEqual(StoryLogic.lifeAmount(scroll: .underOne, age: .fiftyFivePlus).value, 0.4, accuracy: 0.001)
        XCTAssertEqual(StoryLogic.lifeAmount(scroll: .underOne, age: .fiftyFivePlus).unit, "years in your life")
        XCTAssertEqual(StoryLogic.formattedHours(1278), "1,278")
        XCTAssertEqual(StoryLogic.formattedYears(7.3), "7.3")
        XCTAssertEqual(StoryLogic.formattedYears(0.4), "0.4")
    }

    func testReflectionCopyUsesBlockerAndOptionalName() {
        XCTAssertEqual(
            StoryLogic.reflectionLine(blocker: .groupChat, firstName: ""),
            "Then don't wait for the group chat. Start solo. Bring friends when they're ready."
        )
        XCTAssertEqual(
            StoryLogic.reflectionLine(blocker: .tooTired, firstName: "Caden"),
            "Caden, then don't plan. We'll pick something. You just go."
        )
        XCTAssertEqual(
            StoryLogic.reflectionLine(blocker: .unknown, firstName: "  "),
            "You don't have to know. We'll bring the ideas to you."
        )
        XCTAssertEqual(
            StoryLogic.reflectionLine(blocker: .phone, firstName: "Riley"),
            "Riley, then let's give your phone a better job. Open it, pick a detour, put it away."
        )
        XCTAssertEqual(StoryLogic.welcomeBackHeadline(firstName: "Caden"), "Welcome back, Caden.")
        XCTAssertEqual(StoryLogic.welcomeBackHeadline(firstName: ""), "Welcome back.")
        XCTAssertEqual(StoryLogic.sampleHeadline(firstName: "Caden", isReplay: false), "Caden, here's one for you.")
    }

    func testSampleDetourUsesFirstCravingAndLongestFit() {
        XCTAssertEqual(SampleDetours.all.count, 12)
        XCTAssertEqual(
            SampleDetours.match(interests: ["food", "outdoors", "social"], minutes: 30).title,
            "Three flavors in a bite"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: ["food", "outdoors", "social"], minutes: 60).title,
            "Pocket picnic"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: ["social"], minutes: 15).title,
            "Specific compliment"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: ["social"], minutes: 30).title,
            "One curious question"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: ["creative"], minutes: 30).title,
            "Find three shapes"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: ["creative"], minutes: 120).title,
            "Album-cover photo walk"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: [], minutes: 15).title,
            "Name the sky"
        )
        XCTAssertEqual(
            SampleDetours.match(interests: ["sports"], minutes: 60).minutes,
            45
        )
    }

    func testFirstNameSanitizingClipsAndIgnoresBlankInput() {
        XCTAssertEqual(StoryLogic.sanitizedFirstName("  Ada  Lovelace "), "Ada Lovelace")
        XCTAssertEqual(StoryLogic.clippedFirstNameInput(String(repeating: "a", count: 30)).count, StoryLogic.firstNameLimit)
        XCTAssertNil(StoryLogic.displayFirstName("\n"))
        var profile = OnboardingDraft.fresh()
        profile.firstName = "Caden"
        XCTAssertEqual(profile.makeProfile(handle: "alex").handle, "alex")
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
        XCTAssertEqual(draft.firstName, "")
        XCTAssertNil(draft.blocker)
        XCTAssertNil(draft.scrollBand)
        XCTAssertNil(draft.ageBand)
    }

    func testFreshDraftStartsEmpty() {
        let draft = OnboardingDraft.fresh()
        XCTAssertTrue(draft.interests.isEmpty)
        XCTAssertEqual(draft.firstName, "")
        XCTAssertNil(draft.blocker)
        XCTAssertNil(draft.scrollBand)
        XCTAssertNil(draft.ageBand)
        XCTAssertEqual(draft.minutes, 60)
    }

    func testForwardDragResistsWhenAnswerMissing() {
        let draft = OnboardingDraft.fresh()
        let dragged = StoryLogic.dragProgress(from: 5, translation: -200, pageWidth: 400, draft: draft)
        XCTAssertLessThan(dragged, 5.2)
        XCTAssertEqual(StoryLogic.snapTarget(progress: dragged, predicted: dragged, from: 5, draft: draft), 5)
    }

    func testOnboardingRoutesAreGuidedAndQuickOnly() {
        XCTAssertEqual(OnboardingRoute.allCases, [.guided, .quick])
        XCTAssertEqual(OnboardingDraft.fresh(route: .quick).route, .quick)
    }
}
