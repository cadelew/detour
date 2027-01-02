import AuthenticationServices
import XCTest
@testable import Detour

@MainActor
final class AppleSignInTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
        suite = "app.detour.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        RefreshTokenStore.save(nil)
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeApp() throws -> AppModel {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return AppModel(
            api: TestSupport.makeClient(),
            defaults: defaults,
            supabase: try XCTUnwrap(SupabaseConfig(url: "https://abc.supabase.co", key: "sb_publishable_ok")),
            supabaseSession: URLSession(configuration: configuration)
        )
    }

    // MockURLProtocol drops "/v1" wherever it appears, including in Supabase's "/auth/v1".
    private let tokenPath = "/auth/token"

    func testAppleGetsTheHashedNonce() {
        let attempt = AppleSignIn(nonce: "abc")
        let request = ASAuthorizationAppleIDProvider().createRequest()
        attempt.prepare(request)
        XCTAssertEqual(request.nonce, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(request.requestedScopes, [.email])
    }

    func testEveryAttemptHasItsOwnNonce() {
        XCTAssertNotEqual(AppleSignIn().nonce, AppleSignIn().nonce)
        XCTAssertEqual(AppleSignIn().nonce.count, 64)
    }

    func testClosingTheSheetIsNotAnError() throws {
        XCTAssertNil(try AppleSignIn.identityToken(from: .failure(ASAuthorizationError(.canceled))))
        XCTAssertThrowsError(try AppleSignIn.identityToken(from: .failure(ASAuthorizationError(.failed))))
    }

    func testSignsInAndOpensTheAccount() async throws {
        MockURLProtocol.stub("POST", tokenPath, status: 200,
                             json: #"{"access_token":"access","refresh_token":"refresh","expires_in":3600}"#)
        MockURLProtocol.stub("POST", "/auth/session", status: 200, json: TestSupport.meNewJSON)
        let app = try makeApp()
        try await app.signInWithApple(identityToken: "apple-token", nonce: "raw")

        XCTAssertEqual(app.phase, .onboarding)
        let requests = MockURLProtocol.recordedRequests()
        let exchange = try XCTUnwrap(requests.first { $0.url?.host == "abc.supabase.co" })
        XCTAssertEqual(exchange.url?.absoluteString, "https://abc.supabase.co/auth/v1/token?grant_type=id_token")
        let body = try JSONSerialization.jsonObject(with: XCTUnwrap(exchange.httpBody)) as? [String: String]
        XCTAssertEqual(body, ["provider": "apple", "id_token": "apple-token", "nonce": "raw"])
        let session = try XCTUnwrap(requests.first { $0.url?.path == "/v1/auth/session" })
        XCTAssertEqual(session.value(forHTTPHeaderField: "Authorization"), "Bearer access")
    }

    func testARefusedTokenStaysSignedOut() async throws {
        MockURLProtocol.stub("POST", tokenPath, status: 400, json: "{}")
        let app = try makeApp()
        do {
            try await app.signInWithApple(identityToken: "bad", nonce: "raw")
            XCTFail("Expected a refusal")
        } catch {
            XCTAssertFalse(app.api.hasToken)
            XCTAssertFalse(app.isSignedIn)
            XCTAssertNotNil(app.lastError)
        }
    }

    func testOnlyHTTPSCountsAsTheLiveServer() {
        XCTAssertNil(APIClient.hostedBaseURL(""))
        XCTAssertNil(APIClient.hostedBaseURL("http://api.example.com/v1"))
        XCTAssertEqual(APIClient.hostedBaseURL("https://api.example.com/v1")?.host, "api.example.com")
    }
}
