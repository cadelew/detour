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
        finishLogin(app)
        assertSignedInTabs(app)
    }

    func testSkipToSignIn() throws {
        let app = launchApp()
        let skip = app.buttons["story-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 6))
        skip.tap()
        finishLogin(app)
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
        finishLogin(app)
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
        finishLogin(app)
        assertSignedInTabs(app)

        let replayGuided = app.buttons["replay-guided"]
        XCTAssertTrue(replayGuided.waitForExistence(timeout: 2))
        replayGuided.tap()
        XCTAssertTrue(app.buttons["replay-cancel"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["story-skip"].exists)
        advanceReplayToPromise(app)
        let save = app.buttons["story-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 6))
        save.tap()
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout: 10))
    }

    func testSignInBackReturnsToPromise() throws {
        let app = launchApp()
        completeStory(app)
        let back = app.buttons["Back"]
        XCTAssertTrue(back.waitForExistence(timeout: 6))
        back.tap()
        XCTAssertTrue(app.staticTexts["No take-backs."].waitForExistence(timeout: 6))
    }

    func testQuickOnboardingAndTabs() throws {
        let app = launchApp()
        completeStory(app)
        finishLogin(app)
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
        tapNext(app) // payoff
        tapNext(app) // wish
        tapNext(app) // reality
        answerSideQuest(app)
        let blocker = app.buttons["story-blocker-tooTired"]
        XCTAssertTrue(blocker.waitForExistence(timeout: 4))
        blocker.tap()
        tapNext(app)
        XCTAssertTrue(app.staticTexts["Then don't plan. We'll pick something. You just go."].waitForExistence(timeout: 4))
        tapNext(app)
        pickCravings(app)
        let minutes = app.buttons["story-minutes-60"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 4))
        tapNext(app)
        takeTinyDetourAndPromise(app)
    }

    private func advanceReplayToPromise(_ app: XCUIApplication) {
        tapNext(app)
        // The alien from the first run is back, already landed and named.
        XCTAssertTrue(app.staticTexts["It's an alien! It's never seen Earth."].waitForExistence(timeout: 4))
        tapNext(app)
        XCTAssertEqual(app.textFields["story-alien-name"].value as? String, "Pip")
        for _ in 0..<6 { tapNext(app) } // name, reaction, your name, greeting, pass, getting to know you
        let scroll = app.buttons["story-scroll-oneToTwo"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 4))
        scroll.tap()
        tapNext(app)
        let age = app.buttons["story-age-twentyFiveToThirtyFour"]
        XCTAssertTrue(age.waitForExistence(timeout: 4))
        age.tap()
        tapNext(app)
        for _ in 0..<3 { tapNext(app) } // payoff, wish, reality
        answerSideQuest(app)
        let blocker = app.buttons["story-blocker-phone"]
        XCTAssertTrue(blocker.waitForExistence(timeout: 4))
        blocker.tap()
        tapNext(app)
        tapNext(app) // reflection
        tapNext(app) // cravings, already filled from the saved profile
        tapNext(app) // length
        takeTinyDetourAndPromise(app, finish: false)
    }

    private func answerSideQuest(_ app: XCUIApplication) {
        let answer = app.buttons["story-sidequest-sometimes"]
        XCTAssertTrue(answer.waitForExistence(timeout: 4))
        answer.tap()
        tapNext(app)
    }

    private func pickCravings(_ app: XCUIApplication) {
        for interest in ["outdoors", "food", "social"] {
            let tile = app.buttons["story-craving-\(interest)"]
            XCTAssertTrue(tile.waitForExistence(timeout: 4))
            tile.tap()
        }
        tapNext(app)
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
        tapNext(app) // the alien tries the name out
        XCTAssertTrue(app.staticTexts["And what should Pip call you?"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.textFields["story-first-name"].exists)
        tapNext(app)
        tapNext(app) // greeting
        XCTAssertTrue(app.staticTexts["You're its guide now."].waitForExistence(timeout: 4))
        tapNext(app)
        tapNext(app) // getting to know you
    }

    private func takeTinyDetourAndPromise(_ app: XCUIApplication, finish: Bool = true) {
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
        XCTAssertFalse(app.buttons[finish ? "story-next" : "story-save"].isEnabled)
        pledge.press(forDuration: 2.2)
        XCTAssertTrue(app.staticTexts["No take-backs."].waitForExistence(timeout: 4))
        if finish { tapNext(app) }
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

    private func finishLogin(_ app: XCUIApplication) {
        let google = app.buttons["sign-in-google"]
        XCTAssertTrue(google.waitForExistence(timeout: 6))
        let deadline = Date().addingTimeInterval(6)
        while !google.isEnabled, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        google.tap()
    }

    private func assertSignedInTabs(_ app: XCUIApplication) {
        let home = app.buttons["tab-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 10))

        app.buttons["tab-explore"].tap()
        XCTAssertTrue(app.buttons["tab-explore"].waitForExistence(timeout: 6))

        app.buttons["tab-shop"].tap()
        XCTAssertTrue(app.buttons["shop-slot-coat"].waitForExistence(timeout: 6))

        app.buttons["tab-crew"].tap()
        XCTAssertTrue(app.buttons["crew-pad"].waitForExistence(timeout: 6))

        app.buttons["tab-memories"].tap()
        XCTAssertTrue(app.staticTexts["Memories"].waitForExistence(timeout: 6))

        app.buttons["profile-settings"].tap()
        XCTAssertTrue(app.staticTexts["Profile"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["replay-guided"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["replay-quick"].exists)
    }
}
