import XCTest
@testable import Detour

final class WireFixtureTests: XCTestCase {
    func testProfileDecodesExactContractKeys() throws {
        let data = Data(TestSupport.profileJSON.utf8)
        let profile = try JSONDecoder().decode(Profile.self, from: data)
        XCTAssertEqual(profile.handle, "alex")
        XCTAssertEqual(profile.interests, ["outdoors", "culture", "creative"])
        XCTAssertEqual(profile.origin, "campus")
        XCTAssertEqual(profile.minutes, 60)
        XCTAssertEqual(profile.budgetCents, 1500)
        XCTAssertEqual(profile.radiusM, 2000)
        XCTAssertEqual(profile.stepFree, false)
        XCTAssertTrue(profile.isComplete)
    }

    func testDefaultsUsePortableAnywhereOrigin() {
        XCTAssertEqual(Profile.defaults.origin, "anywhere")
        XCTAssertTrue(Profile.originChoices.contains("anywhere"))
        XCTAssertTrue(Profile.originChoices.contains("campus"))
        var profile = Profile.defaults
        profile.handle = "alex"
        XCTAssertTrue(profile.isComplete)
        profile.origin = "campus"
        XCTAssertTrue(profile.isComplete)
    }

    func testProfileEncodesListedWireFields() throws {
        let profile = try JSONDecoder().decode(Profile.self, from: Data(TestSupport.profileJSON.utf8))
        let encoded = try JSONEncoder().encode(profile)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["handle", "interests", "origin", "minutes", "budgetCents", "radiusM", "stepFree"])
    }

    func testMeAllowsNullProfile() throws {
        let me = try JSONDecoder().decode(Me.self, from: Data(TestSupport.meNewJSON.utf8))
        XCTAssertEqual(me.id, "11111111-1111-4111-8111-111111111111")
        XCTAssertNil(me.profile)
    }

    func testLoginResponseFixture() throws {
        let response = try JSONDecoder().decode(DevLoginResponse.self, from: Data(TestSupport.loginJSON.utf8))
        XCTAssertEqual(response.token, "tok_alex")
        XCTAssertEqual(response.expiresAt, "2027-01-16T18:00:00.000Z")
        XCTAssertNil(response.me.profile)
        XCTAssertNotNil(WireDate.parse(response.expiresAt))
    }

    func testErrorEnvelopeFixture() throws {
        let json = #"{"error":{"code":"age_required","message":"Adults only."}}"#
        let envelope = try JSONDecoder().decode(APIErrorEnvelope.self, from: Data(json.utf8))
        XCTAssertEqual(envelope.error.code, "age_required")
        XCTAssertEqual(envelope.error.message, "Adults only.")
    }

    func testHealthFixture() throws {
        let json = #"{"ok":true,"database":"embedded"}"#
        let health = try JSONDecoder().decode(HealthStatus.self, from: Data(json.utf8))
        XCTAssertTrue(health.ok)
        XCTAssertEqual(health.database, "embedded")
    }

    func testOKFixture() throws {
        let ok = try JSONDecoder().decode(OK.self, from: Data(#"{"ok":true}"#.utf8))
        XCTAssertTrue(ok.ok)
    }

    func testWireDateRoundTrip() {
        let raw = "2027-01-15T18:00:00.000Z"
        let date = WireDate.parse(raw)
        XCTAssertNotNil(date)
        XCTAssertEqual(WireDate.format(date!), raw)
        XCTAssertNil(WireDate.parse("not-a-date"))
    }

    func testHandleNormalizationAndValidation() {
        var profile = Profile.defaults
        profile.handle = "  Alex_1 "
        XCTAssertEqual(profile.normalizedHandle, "alex_1")
        XCTAssertTrue(profile.replacingHandleWithNormalized().isHandleValid)
        profile.handle = "A"
        XCTAssertFalse(profile.isHandleValid)
        profile.handle = "alex-1"
        XCTAssertFalse(profile.isHandleValid)
        XCTAssertEqual(Persona.jo.suggestedHandle, "jo_")
        XCTAssertTrue({
            var draft = Profile.defaults
            draft.handle = Persona.jo.suggestedHandle
            return draft.isHandleValid
        }())
    }

    func testJoinKeepsV1Prefix() {
        let url = APIClient.join(baseURL: URL(string: "http://127.0.0.1:8787/v1")!, path: "/health")
        XCTAssertEqual(url?.absoluteString, "http://127.0.0.1:8787/v1/health")
        let me = APIClient.join(baseURL: URL(string: "http://127.0.0.1:8787/v1")!, path: "/me")
        XCTAssertEqual(me?.absoluteString, "http://127.0.0.1:8787/v1/me")
    }

    func testDebugLaunchOverrideAcceptsOnlyIsolatedSmokePort() {
        XCTAssertEqual(APIClient.isolatedSmokeBaseURL.absoluteString, "http://127.0.0.1:18787/v1")
        XCTAssertEqual(APIClient.simulatorDebugBaseURL.absoluteString, "http://127.0.0.1:8787/v1")
        XCTAssertNil(APIClient.debugLaunchOverride())
    }
}
