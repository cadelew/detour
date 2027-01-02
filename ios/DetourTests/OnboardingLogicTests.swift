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
            .welcome, .landing, .alienName, .alienReaction, .name, .greeting, .guide, .gettingToKnow,
            .scroll, .age, .payoff, .promise, .reality, .sideQuest, .blocker, .reflection, .cravings, .length,
            .tinyDetour, .found, .pace, .pledge,
        ])
        XCTAssertEqual(StoryPage.allCases.map(\.rawValue), Array(0..<StoryPage.count))
        XCTAssertEqual(StoryLogic.page(for: 0), .welcome)
        XCTAssertEqual(StoryLogic.page(for: 99), .pledge)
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
        draft.toggleBlocker(.tooTired)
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
        draft.toggleBlocker(.phone)
        draft.minutes = 30
        draft.interests = ["culture", "creative", "sports"]
        XCTAssertEqual(draft.firstName, "Caden")
        XCTAssertEqual(draft.scrollBand, .fiveToSix)
        XCTAssertEqual(draft.ageBand, .eighteenToTwentyFour)
        XCTAssertEqual(draft.blockers, [.phone])
        XCTAssertEqual(draft.minutes, 30)
        XCTAssertEqual(draft.interests, ["culture", "creative", "sports"])
        XCTAssertTrue(draft.canContinueInterests)
    }

    func testAtMostTwoBlockers() {
        var draft = OnboardingDraft.fresh()
        draft.toggleBlocker(.phone)
        draft.toggleBlocker(.groupChat)
        draft.toggleBlocker(.unknown)
        XCTAssertEqual(draft.blockers, [.phone, .groupChat])
        draft.toggleBlocker(.phone)
        XCTAssertEqual(draft.blockers, [.groupChat])
    }

    func testTwoBlockersReadAsOneAnswer() {
        XCTAssertEqual(
            StoryLogic.reflectionLine(blockers: [.phone, .groupChat], firstName: "Sam"),
            "Sam, start solo, bring friends later. Let your phone send you outside."
        )
        XCTAssertEqual(StoryLogic.reflectionLine(blockers: [], firstName: ""), "We'll pick something. You just go.")
    }

    func testAlienGrowsWithXP() {
        XCTAssertEqual(GrowthStage.at(xp: 0), .tourist)
        XCTAssertEqual(GrowthStage.at(xp: 999), .tourist)
        XCTAssertEqual(GrowthStage.at(xp: 1_000), .local)
        XCTAssertEqual(GrowthStage.at(xp: 5_000), .legend)
        XCTAssertEqual(GrowthStage.progress(xp: 500), 0.5, accuracy: 0.001)
        XCTAssertEqual(GrowthStage.progress(xp: 9_000), 1)
    }

    func testNameFilter() {
        for name in ["", "Pip", "Caden", "Cassie", "Shital", "Dickens", "Mary Jane"] {
            XCTAssertTrue(NameFilter.isAllowed(name), name)
        }
        for name in ["shit", "Sh1t", "f u c k", "F.U.C.K", "B1tch", "ass", "Big Ass"] {
            XCTAssertFalse(NameFilter.isAllowed(name), name)
        }
        var draft = OnboardingDraft.fresh()
        draft.companion.name = "Fuck"
        XCTAssertFalse(StoryLogic.canAdvance(from: .alienName, draft: draft))
        draft.firstName = "Fuck"
        XCTAssertFalse(StoryLogic.canAdvance(from: .name, draft: draft))
    }

    func testFlickTurnsPageBeforeHalfway() {
        var draft = OnboardingDraft.fresh()
        draft.scrollBand = .oneToTwo
        let scroll = StoryPage.scroll.progress
        let age = StoryPage.age.progress
        func snap(_ progress: Double, _ predicted: Double, from: Double) -> Double {
            StoryLogic.snapTarget(progress: progress, predicted: predicted, from: from, draft: draft)
        }
        XCTAssertEqual(snap(scroll + 0.2, scroll + 0.3, from: scroll), scroll)
        XCTAssertEqual(snap(scroll + 0.26, scroll + 0.3, from: scroll), age)
        XCTAssertEqual(snap(scroll + 0.1, scroll + 0.6, from: scroll), age)
        XCTAssertEqual(snap(age - 0.2, age - 0.6, from: age), scroll)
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
            StoryLogic.reflectionLine(blockers: [.groupChat], firstName: ""),
            "Then don't wait for the group chat. Start solo. Bring friends when they're ready."
        )
        XCTAssertEqual(
            StoryLogic.reflectionLine(blockers: [.tooTired], firstName: "Caden"),
            "Caden, then don't plan. We'll pick something. You just go."
        )
        XCTAssertEqual(
            StoryLogic.reflectionLine(blockers: [.unknown], firstName: "  "),
            "You don't have to know. We'll bring the ideas to you."
        )
        XCTAssertEqual(
            StoryLogic.reflectionLine(blockers: [.phone], firstName: "Riley"),
            "Riley, then let's give your phone a better job. Open it, pick a detour, put it away."
        )
        XCTAssertEqual(StoryLogic.welcomeBackHeadline(firstName: "Caden"), "Welcome back, Caden.")
        XCTAssertEqual(StoryLogic.welcomeBackHeadline(firstName: ""), "Welcome back.")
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
        XCTAssertEqual(draft.blockers, [])
        XCTAssertNil(draft.scrollBand)
        XCTAssertNil(draft.ageBand)
    }

    func testFreshDraftStartsEmpty() {
        let draft = OnboardingDraft.fresh()
        XCTAssertTrue(draft.interests.isEmpty)
        XCTAssertEqual(draft.firstName, "")
        XCTAssertEqual(draft.blockers, [])
        XCTAssertNil(draft.scrollBand)
        XCTAssertNil(draft.ageBand)
        XCTAssertEqual(draft.minutes, 60)
    }

    func testForwardDragResistsWhenAnswerMissing() {
        let draft = OnboardingDraft.fresh()
        let start = StoryPage.scroll.progress
        let dragged = StoryLogic.dragProgress(from: start, translation: -200, pageWidth: 400, draft: draft)
        XCTAssertLessThan(dragged, start + 0.2)
        XCTAssertEqual(StoryLogic.snapTarget(progress: dragged, predicted: dragged, from: start, draft: draft), start)
    }

    func testOnboardingRoutesAreGuidedAndQuickOnly() {
        XCTAssertEqual(OnboardingRoute.allCases, [.guided, .quick])
        XCTAssertEqual(OnboardingDraft.fresh(route: .quick).route, .quick)
    }
}
