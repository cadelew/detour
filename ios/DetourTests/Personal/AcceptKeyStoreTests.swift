import XCTest
@testable import Detour

final class AcceptKeyStoreTests: XCTestCase {
    func testRetryReusesTheSameIdempotencyKey() {
        var store = AcceptKeyStore()
        store.bind(userId: "user-a")
        let first = store.key(for: "quest-1")
        let retry = store.key(for: "quest-1")
        XCTAssertEqual(first, retry)
        XCTAssertEqual(first, first.lowercased())
        XCTAssertNotNil(UUID(uuidString: first))
    }

    func testDifferentQuestsGetDifferentKeys() {
        var store = AcceptKeyStore()
        store.bind(userId: "user-a")
        let first = store.key(for: "quest-1")
        let second = store.key(for: "quest-2")
        XCTAssertNotEqual(first, second)
    }

    func testClearingAfterSuccessIssuesANewKey() {
        var store = AcceptKeyStore()
        store.bind(userId: "user-a")
        let first = store.key(for: "quest-1")
        store.clear(questId: "quest-1")
        let next = store.key(for: "quest-1")
        XCTAssertNotEqual(first, next)
    }

    func testAccountSwitchDropsPreviousKeys() {
        var store = AcceptKeyStore()
        store.bind(userId: "user-a")
        let alex = store.key(for: "quest-1")
        store.bind(userId: "user-b")
        XCTAssertNil(store.existingKey(for: "quest-1"))
        let sam = store.key(for: "quest-1")
        XCTAssertNotEqual(alex, sam)
        XCTAssertEqual(store.boundUserId, "user-b")
    }
}
