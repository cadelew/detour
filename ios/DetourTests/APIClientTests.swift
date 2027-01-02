import XCTest
@testable import Detour

final class APIClientTests: XCTestCase {
    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
    }

    func testGETHealthDecodesSuccess() async throws {
        MockURLProtocol.stub("GET", "/health", status: 200, json: #"{"ok":true,"database":"embedded"}"#)
        let client = TestSupport.makeClient()
        let health: HealthStatus = try await client.send("GET", "/health")
        XCTAssertTrue(health.ok)
        XCTAssertEqual(health.database, "embedded")
        let request = try XCTUnwrap(MockURLProtocol.recordedRequests().first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:8787/v1/health")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(request.value(forHTTPHeaderField: APIClient.catalogHeaderName), APIClient.catalogHeaderValue)
        XCTAssertNil(request.httpBody)
    }

    func testJoinKeepsTheQueryOutOfThePath() throws {
        let base = try XCTUnwrap(URL(string: "http://127.0.0.1:8787/v1"))
        XCTAssertEqual(
            APIClient.join(baseURL: base, path: "/people/search?q=may_1")?.absoluteString,
            "http://127.0.0.1:8787/v1/people/search?q=may_1"
        )
        XCTAssertEqual(APIClient.join(baseURL: base, path: "/friends")?.absoluteString, "http://127.0.0.1:8787/v1/friends")
    }

    func testLoginSendsJSONWithoutBearer() async throws {
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginJSON)
        let client = TestSupport.makeClient()
        let response: DevLoginResponse = try await client.send(
            "POST",
            "/dev/login",
            body: DevLoginRequest(persona: "alex", adult: true)
        )
        XCTAssertEqual(response.token, "tok_alex")
        let request = try XCTUnwrap(MockURLProtocol.recordedRequests().first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let body = try XCTUnwrap(request.httpBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(object["persona"] as? String, "alex")
        XCTAssertEqual(object["adult"] as? Bool, true)
    }

    func testAuthenticatedPUTAttachesBearer() async throws {
        MockURLProtocol.stub("PUT", "/me", status: 200, json: TestSupport.meReadyJSON)
        let client = TestSupport.makeClient()
        client.setToken("tok_alex")
        let profile = try JSONDecoder().decode(Profile.self, from: Data(TestSupport.profileJSON.utf8))
        let me: Me = try await client.send("PUT", "/me", body: profile)
        XCTAssertEqual(me.profile?.handle, "alex")
        let request = try XCTUnwrap(MockURLProtocol.recordedRequests().first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok_alex")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Detour-Catalog"), "anywhere")
        XCTAssertEqual(request.httpMethod, "PUT")
    }

    func testHTTPErrorMapsContractEnvelope() async {
        MockURLProtocol.stub(
            "POST",
            "/dev/login",
            status: 403,
            json: #"{"error":{"code":"age_required","message":"Adults only."}}"#
        )
        let client = TestSupport.makeClient()
        do {
            let _: DevLoginResponse = try await client.send(
                "POST",
                "/dev/login",
                body: DevLoginRequest(persona: "alex", adult: false)
            )
            XCTFail("Expected APIError")
        } catch let error as APIError {
            XCTAssertEqual(error.status, 403)
            XCTAssertEqual(error.code, "age_required")
            XCTAssertEqual(error.message, "Adults only.")
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testRateLimitCapturesRetryAfter() async {
        MockURLProtocol.stub(
            "GET",
            "/me",
            status: 429,
            json: #"{"error":{"code":"rate_limited","message":"Slow down."}}"#,
            headers: ["Retry-After": "12"]
        )
        let client = TestSupport.makeClient()
        client.setToken("tok_alex")
        do {
            let _: Me = try await client.send("GET", "/me")
            XCTFail("Expected APIError")
        } catch let error as APIError {
            XCTAssertEqual(error.status, 429)
            XCTAssertEqual(error.code, "rate_limited")
            XCTAssertEqual(error.retryAfter, 12)
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testUnauthorizedClearsToken() async {
        MockURLProtocol.stub(
            "GET",
            "/me",
            status: 401,
            json: #"{"error":{"code":"unauthorized","message":"Sign in again."}}"#
        )
        let client = TestSupport.makeClient()
        client.setToken("tok_alex")
        do {
            let _: Me = try await client.send("GET", "/me")
            XCTFail("Expected APIError")
        } catch let error as APIError {
            XCTAssertEqual(error.code, "unauthorized")
        } catch {
            XCTFail("Unexpected error \(error)")
        }
        XCTAssertFalse(client.hasToken)
    }

    func testOfflineMapsTransportError() async {
        MockURLProtocol.stubFailure("GET", "/health", error: URLError(.cannotConnectToHost))
        let client = TestSupport.makeClient()
        do {
            let _: HealthStatus = try await client.send("GET", "/health")
            XCTFail("Expected offline error")
        } catch let error as TransportError {
            XCTAssertEqual(error, .offline)
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testIdempotencyKeyHeader() async throws {
        MockURLProtocol.stub("POST", "/quests/abc/accept", status: 200, json: #"{"ok":true}"#)
        let client = TestSupport.makeClient()
        client.setToken("tok_alex")
        let _: OK = try await client.send("POST", "/quests/abc/accept", body: EmptyBody(), key: "22222222-2222-4222-8222-222222222222")
        let request = try XCTUnwrap(MockURLProtocol.recordedRequests().first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Idempotency-Key"), "22222222-2222-4222-8222-222222222222")
    }
}
