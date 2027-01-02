import XCTest
@testable import Detour

final class SupabaseAuthTests: XCTestCase {
    func testStaysOffWithoutAPublicKey() {
        XCTAssertNil(SupabaseConfig(url: "https://abc.supabase.co", key: ""))
        XCTAssertNil(SupabaseConfig(url: "https://abc.supabase.co", key: "sb_secret_oops"))
        XCTAssertNil(SupabaseConfig(url: "http://abc.supabase.co", key: "sb_publishable_ok"))
        XCTAssertNotNil(SupabaseConfig(url: "https://abc.supabase.co", key: "sb_publishable_ok"))
    }

    func testRefreshRequest() throws {
        let config = try XCTUnwrap(SupabaseConfig(url: "https://abc.supabase.co", key: "sb_publishable_ok"))
        let request = try SupabaseClient(config: config)
            .request("token", query: "grant_type=refresh_token", body: ["refresh_token": "r"])
        XCTAssertEqual(request.url?.absoluteString, "https://abc.supabase.co/auth/v1/token?grant_type=refresh_token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "apikey"), "sb_publishable_ok")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }
}
