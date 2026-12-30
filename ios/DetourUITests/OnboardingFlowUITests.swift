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
        completeWelcome(app)
        advanceGuided(app)
        finishLogin(app, persona: "persona-alex")
        assertSignedInTabs(app)
    }

    func testQuickOnboardingAndTabs() throws {
        let app = launchApp()
        completeWelcome(app)
        advanceGuided(app)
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
        app.launchArguments += [IsolatedSmoke.launchArgument, IsolatedSmoke.baseURL.absoluteString]
        app.launch()
        XCTAssertTrue(app.staticTexts["detour"].waitForExistence(timeout: 8) || app.buttons["welcome-guided"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["welcome-skip"].exists)
        XCTAssertFalse(app.buttons["welcome-quick"].exists)
        XCTAssertFalse(app.buttons["Quick setup"].exists)
        XCTAssertFalse(app.buttons["Try a guided detour"].exists)
        let takeDetour = app.buttons["welcome-guided"]
        XCTAssertTrue(takeDetour.waitForExistence(timeout: 6))
        XCTAssertEqual(takeDetour.label, "Take a detour")
        return app
    }

    private func completeWelcome(_ app: XCUIApplication) {
        let button = app.buttons["welcome-guided"]
        XCTAssertTrue(button.waitForExistence(timeout: 6))
        button.tap()
    }

    private func advanceGuided(_ app: XCUIApplication) {
        for _ in 0..<3 {
            XCTAssertFalse(app.buttons["onboarding-skip"].exists)
            let next = app.buttons["onboarding-continue"]
            XCTAssertTrue(next.waitForExistence(timeout: 4))
            next.tap()
        }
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
