import XCTest

final class OnboardingFlowUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
        try await super.setUp()
        try await IsolatedSmoke.skipUnlessReady()
        try await IsolatedSmoke.resetPersonas()
    }

    func testGuidedOnboardingAndTabs() throws {
        let app = launchApp()
        completeStory(app)
        finishLogin(app, persona: "persona-alex")
        assertSignedInTabs(app)
    }

    func testSkipToSignIn() throws {
        let app = launchApp()
        let skip = app.buttons["story-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 6))
        skip.tap()
        let sample = app.descendants(matching: .any)["sample-quest-preview"]
        XCTAssertTrue(sample.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Here's one for you."].waitForExistence(timeout: 4))
        let takeDetour = app.buttons["welcome-guided"]
        XCTAssertTrue(takeDetour.waitForExistence(timeout: 6))
        takeDetour.tap()
        finishLogin(app, persona: "persona-alex")
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout: 10))
    }

    func testBackKeepsAnswers() throws {
        let app = launchApp()
        landAndName(app)
        let scroll = app.buttons["story-scroll-threeToFour"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 4))
        scroll.tap()
        tapNext(app)
        let age = app.buttons["story-age-twentyFiveToThirtyFour"]
        XCTAssertTrue(age.waitForExistence(timeout: 4))
        age.tap()
        tapNext(app)
        XCTAssertTrue(app.staticTexts["1,278"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["7.3"].waitForExistence(timeout: 4))
        app.buttons["story-back"].tap()
        XCTAssertTrue(app.buttons["story-age-twentyFiveToThirtyFour"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["story-age-twentyFiveToThirtyFour"].isSelected)
    }

    func testReturningLaunchGoesToShortScreen() throws {
        let app = launchApp()
        completeStory(app)
        finishLogin(app, persona: "persona-sam")
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout: 10))

        app.terminate()
        app.launchArguments.removeAll { $0 == "-DetourResetOnboarding" }
        app.launch()
        XCTAssertTrue(app.staticTexts["Welcome back."].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["story-replay-intro"].exists)
        XCTAssertFalse(app.buttons["story-skip"].exists)
    }

    func testReplaySaves() throws {
        let app = launchApp()
        completeStory(app)
        finishLogin(app, persona: "persona-alex")
        assertSignedInTabs(app)

        let replayGuided = app.buttons["replay-guided"]
        XCTAssertTrue(replayGuided.waitForExistence(timeout: 2))
        replayGuided.tap()
        XCTAssertTrue(app.buttons["replay-cancel"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["story-skip"].exists)
        advanceReplayToLaunch(app)
        let save = app.buttons["story-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 6))
        save.tap()
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout: 10))
    }

    func testSignInBackReturnsToLaunch() throws {
        let app = launchApp()
        completeStory(app)
        let back = app.buttons["Back"]
        XCTAssertTrue(back.waitForExistence(timeout: 6))
        back.tap()
        XCTAssertTrue(app.buttons["welcome-guided"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Here's one for you."].waitForExistence(timeout: 4))
        XCTAssertTrue(app.descendants(matching: .any)["sample-quest-preview"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["story-next"].exists)
    }

    func testQuickOnboardingAndTabs() throws {
        let app = launchApp()
        completeStory(app)
        finishLogin(app, persona: "persona-sam")
        assertSignedInTabs(app)

        let replayQuick = app.buttons["replay-quick"]
        XCTAssertTrue(replayQuick.waitForExistence(timeout: 2))
        replayQuick.tap()

        let continueButton = app.buttons["onboarding-continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        continueButton.tap()
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout: 10))
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [IsolatedSmoke.launchArgument, IsolatedSmoke.baseURL.absoluteString, "-DetourResetOnboarding"]
        app.launch()
        XCTAssertTrue(
            app.buttons["story-next"].waitForExistence(timeout: 8)
                || app.buttons["welcome-guided"].waitForExistence(timeout: 2)
        )
        XCTAssertFalse(app.buttons["welcome-skip"].exists)
        XCTAssertFalse(app.buttons["welcome-quick"].exists)
        XCTAssertFalse(app.buttons["Quick setup"].exists)
        XCTAssertFalse(app.buttons["Try a guided detour"].exists)
        return app
    }

    private func completeStory(_ app: XCUIApplication) {
        landAndName(app)
        let scroll = app.buttons["story-scroll-oneToTwo"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 4))
        scroll.tap()
        tapNext(app)
        let age = app.buttons["story-age-twentyFiveToThirtyFour"]
        XCTAssertTrue(age.waitForExistence(timeout: 4))
        age.tap()
        tapNext(app)
        XCTAssertTrue(app.staticTexts["548"].waitForExistence(timeout: 4))
        tapNext(app)
        tapNext(app)
        let blocker = app.buttons["story-blocker-tooTired"]
        XCTAssertTrue(blocker.waitForExistence(timeout: 4))
        blocker.tap()
        tapNext(app)
        XCTAssertTrue(app.staticTexts["Then don't plan. We'll pick something. You just go."].waitForExistence(timeout: 4))
        tapNext(app)
        let surprise = app.buttons["story-surprise"]
        XCTAssertTrue(surprise.waitForExistence(timeout: 4))
        if !surprise.isHittable {
            app.swipeUp()
        }
        surprise.tap()
        let next = app.buttons["story-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 4))
        XCTAssertTrue(next.isEnabled)
        next.tap()
        let minutes = app.buttons["story-minutes-60"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 4))
        tapNext(app)
        takeTinyDetourAndPromise(app)
        XCTAssertTrue(app.descendants(matching: .any)["sample-quest-preview"].waitForExistence(timeout: 6))
        let takeDetour = app.buttons["welcome-guided"]
        XCTAssertTrue(takeDetour.waitForExistence(timeout: 6))
        XCTAssertEqual(takeDetour.label, "Take a detour")
        takeDetour.tap()
    }

    private func advanceReplayToLaunch(_ app: XCUIApplication) {
        tapNext(app)
        // The alien from the first run is back, already landed and named.
        XCTAssertTrue(app.staticTexts["It's an alien! It's never seen Earth."].waitForExistence(timeout: 4))
        tapNext(app)
        XCTAssertEqual(app.textFields["story-alien-name"].value as? String, "Pip")
        tapNext(app)
        tapNext(app)
        tapNext(app)
        let scroll = app.buttons["story-scroll-oneToTwo"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 4))
        scroll.tap()
        tapNext(app)
        let age = app.buttons["story-age-twentyFiveToThirtyFour"]
        XCTAssertTrue(age.waitForExistence(timeout: 4))
        age.tap()
        tapNext(app)
        tapNext(app)
        tapNext(app)
        let blocker = app.buttons["story-blocker-phone"]
        XCTAssertTrue(blocker.waitForExistence(timeout: 4))
        blocker.tap()
        tapNext(app)
        tapNext(app)
        tapNext(app)
        tapNext(app)
        takeTinyDetourAndPromise(app)
    }

    /// Knocks on the ship, calls the alien Pip, leaves the first name blank and accepts the visitor pass.
    private func landAndName(_ app: XCUIApplication) {
        tapNext(app)
        let ship = app.buttons["story-ship"]
        XCTAssertTrue(ship.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Knock on the hatch."].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["story-next"].isEnabled)
        for _ in 0..<5 { ship.tap() }
        XCTAssertTrue(app.staticTexts["It's an alien! It's never seen Earth."].waitForExistence(timeout: 4))
        tapNext(app)
        let alienName = app.textFields["story-alien-name"]
        XCTAssertTrue(alienName.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["story-next"].isEnabled)
        alienName.tap()
        alienName.typeText("Pip")
        tapNext(app)
        XCTAssertTrue(app.staticTexts["And what should Pip call you?"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.textFields["story-first-name"].exists)
        tapNext(app)
        XCTAssertTrue(app.staticTexts["You're its guide now."].waitForExistence(timeout: 4))
        tapNext(app)
    }

    private func takeTinyDetourAndPromise(_ app: XCUIApplication) {
        let look = app.buttons["story-look"]
        XCTAssertTrue(look.waitForExistence(timeout: 4))
        look.tap()
        app.buttons["story-found"].tap()
        let cup = app.buttons["story-find-cup"]
        XCTAssertTrue(cup.waitForExistence(timeout: 4))
        cup.tap()
        tapNext(app)
        XCTAssertTrue(app.staticTexts["A cup! Pip wants to live in it."].waitForExistence(timeout: 4))
        tapNext(app)
        let pace = app.buttons["story-pace-weekly"]
        XCTAssertTrue(pace.waitForExistence(timeout: 4))
        pace.tap()
        tapNext(app)
        let pledge = app.buttons["story-pledge"]
        XCTAssertTrue(pledge.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["story-next"].isEnabled)
        pledge.press(forDuration: 2.2)
        XCTAssertTrue(app.staticTexts["No take-backs."].waitForExistence(timeout: 4))
        tapNext(app)
    }

    private func tapNext(_ app: XCUIApplication) {
        let next = app.buttons["story-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 6))
        let deadline = Date().addingTimeInterval(3)
        while !next.isHittable, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        next.tap()
    }

    private func finishLogin(_ app: XCUIApplication, persona: String) {
        XCTAssertFalse(app.buttons["preview-continue"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["sample-quest-preview"].exists)

        let age = app.switches["age-toggle"]
        XCTAssertTrue(age.waitForExistence(timeout: 6))
        if age.value as? String != "1" {
            age.tap()
        }

        let personaButton = app.buttons[persona]
        XCTAssertTrue(personaButton.waitForExistence(timeout: 2))
        personaButton.tap()

        let start = app.buttons["get-started"]
        XCTAssertTrue(start.waitForExistence(timeout: 2))
        XCTAssertTrue(start.isEnabled)
        start.tap()
    }

    private func assertSignedInTabs(_ app: XCUIApplication) {
        let home = app.buttons["tab-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 10))

        app.buttons["tab-explore"].tap()
        XCTAssertTrue(app.buttons["tab-explore"].waitForExistence(timeout: 6))

        app.buttons["tab-crew"].tap()
        XCTAssertTrue(
            app.staticTexts["suspects."].waitForExistence(timeout: 6)
                || app.buttons["Create a crew"].waitForExistence(timeout: 2)
        )

        app.buttons["tab-memories"].tap()
        XCTAssertTrue(app.buttons["tab-memories"].waitForExistence(timeout: 6))

        app.buttons["profile-settings"].tap()
        XCTAssertTrue(app.staticTexts["Profile"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["replay-guided"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["replay-quick"].exists)
    }
}
