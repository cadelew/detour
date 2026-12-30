import XCTest
@testable import Detour

@MainActor
final class AppModelGateTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
        BillingSession.shared.setUser(nil)
        suiteName = "app.detour.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        if let suiteName {
            UserDefaults.standard.removePersistentDomain(forName: suiteName)
        }
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func makeApp(api: APIClient) -> AppModel {
        AppModel(api: api, defaults: defaults)
    }

    func testBootstrapSignsOutWhenHealthy() async {
        MockURLProtocol.stub("GET", "/health", status: 200, json: #"{"ok":true,"database":"embedded"}"#)
        let app = makeApp(api: TestSupport.makeClient())
        await app.bootstrap()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertEqual(app.health?.database, "embedded")
        XCTAssertEqual(app.userId, "")
    }

    func testAgeGateKeepsUserSignedOut() async {
        MockURLProtocol.stub("GET", "/health", status: 200, json: #"{"ok":true,"database":"embedded"}"#)
        MockURLProtocol.stub(
            "POST",
            "/dev/login",
            status: 403,
            json: #"{"error":{"code":"age_required","message":"Adults only."}}"#
        )
        let app = makeApp(api: TestSupport.makeClient())
        await app.bootstrap()
        do {
            try await app.login(persona: .alex, adult: false)
            XCTFail("Expected age gate")
        } catch {
            XCTAssertEqual(app.phase, .signedOut)
            XCTAssertEqual(app.lastError, "Detour is for adults 18 and older.")
            XCTAssertFalse(app.api.hasToken)
        }
    }

    func testLoginWithoutProfileEntersOnboarding() async throws {
        MockURLProtocol.stub("GET", "/health", status: 200, json: #"{"ok":true,"database":"embedded"}"#)
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginJSON)
        let app = makeApp(api: TestSupport.makeClient())
        await app.bootstrap()
        try await app.login(persona: .alex, adult: true)
        XCTAssertEqual(app.phase, .onboarding)
        XCTAssertEqual(app.userId, "11111111-1111-4111-8111-111111111111")
        XCTAssertTrue(app.api.hasToken)
    }

    func testSaveProfileOpensTabsAndInvalidates() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginJSON)
        MockURLProtocol.stub("PUT", "/me", status: 200, json: TestSupport.meReadyJSON)
        let app = makeApp(api: TestSupport.makeClient())
        try await app.login(persona: .alex, adult: true)
        let before = app.revision
        var draft = Profile.defaults
        draft.handle = "alex"
        try await app.saveProfile(draft)
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.profile.handle, "alex")
        XCTAssertGreaterThan(app.revision, before)
        XCTAssertEqual(BillingSession.shared.currentUserID, "11111111-1111-4111-8111-111111111111")
    }

    func testReturningLoginKeepsSavedLegacyProfile() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginReadyJSON)
        let app = makeApp(api: TestSupport.makeClient())
        try await app.login(persona: .alex, adult: true)
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.profile.origin, "campus")
        XCTAssertEqual(app.profile.handle, "alex")
    }

    func testReplayCancelLeavesSavedProfileIntact() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginReadyJSON)
        let app = makeApp(api: TestSupport.makeClient())
        try await app.login(persona: .alex, adult: true)
        app.beginReplay(.guided)
        XCTAssertTrue(app.isReplayingOnboarding)
        app.onboardingDraft.minutes = 15
        app.cancelReplay()
        XCTAssertFalse(app.isReplayingOnboarding)
        XCTAssertEqual(app.profile.minutes, 60)
        XCTAssertEqual(app.profile.origin, "campus")
    }

    func testAccountSwitchClearsIdentity() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginReadyJSON)
        MockURLProtocol.stub("POST", "/logout", status: 200, json: #"{"ok":true}"#)
        let app = makeApp(api: TestSupport.makeClient())
        try await app.login(persona: .alex, adult: true)
        XCTAssertEqual(app.phase, .ready)
        XCTAssertEqual(app.profile.handle, "alex")
        await app.switchAccount()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertEqual(app.userId, "")
        XCTAssertFalse(app.api.hasToken)
        XCTAssertNil(app.persona)
        XCTAssertNil(BillingSession.shared.currentUserID)
        XCTAssertNil(app.calendarAvailability.freeNowMinutes)
    }

    func testUnauthorizedDuringRestoreSignsOut() async {
        MockURLProtocol.stub("GET", "/health", status: 200, json: #"{"ok":true,"database":"embedded"}"#)
        MockURLProtocol.stub(
            "GET",
            "/me",
            status: 401,
            json: #"{"error":{"code":"unauthorized","message":"Sign in again."}}"#
        )
        let client = TestSupport.makeClient()
        client.setToken("stale")
        let app = makeApp(api: client)
        await app.bootstrap()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertFalse(app.api.hasToken)
    }

    func testDeleteAccountClearsSessionAfterServerOK() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginReadyJSON)
        MockURLProtocol.stub("DELETE", "/account", status: 200, json: #"{"ok":true}"#)
        let app = makeApp(api: TestSupport.makeClient())
        try await app.login(persona: .alex, adult: true)
        try await app.deleteAccount()
        XCTAssertEqual(app.phase, .signedOut)
        XCTAssertEqual(app.userId, "")
        XCTAssertFalse(app.api.hasToken)
        XCTAssertNil(BillingSession.shared.currentUserID)
        XCTAssertFalse(app.hasCompletedOnboarding)
    }

    func testCompletionFlagIsSetKeptAndCleared() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginReadyJSON)
        MockURLProtocol.stub("POST", "/logout", status: 200, json: #"{"ok":true}"#)
        MockURLProtocol.stub("DELETE", "/account", status: 200, json: #"{"ok":true}"#)
        let app = makeApp(api: TestSupport.makeClient())
        XCTAssertFalse(app.hasCompletedOnboarding)
        try await app.login(persona: .alex, adult: true)
        XCTAssertTrue(app.hasCompletedOnboarding)
        await app.signOut()
        XCTAssertTrue(app.hasCompletedOnboarding)
        try await app.login(persona: .alex, adult: true)
        try await app.deleteAccount()
        XCTAssertFalse(app.hasCompletedOnboarding)
    }
}
