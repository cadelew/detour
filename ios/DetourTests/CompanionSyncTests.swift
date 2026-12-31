import XCTest
@testable import Detour

final class CompanionSyncTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private let pip = Companion(alien: .noodle, coat: .grape, name: "Pip")
    private let mort = Companion(alien: .oneEye, coat: .moss, name: "Mort")

    override func setUp() {
        suite = "app.detour.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testANewAlienBelongsToTheFirstPersonToSignIn() {
        let store = CompanionStore(defaults: defaults)
        store.save(pip)
        XCTAssertEqual(store.settle(for: "a", account: nil), pip)
        XCTAssertEqual(store.owner, "a")
        XCTAssertTrue(store.unsynced)
    }

    func testTheAccountsAlienComesBack() {
        let store = CompanionStore(defaults: defaults)
        store.save(pip)
        XCTAssertEqual(store.settle(for: "a", account: mort), mort)
        XCTAssertEqual(store.companion, mort)
        XCTAssertFalse(store.unsynced)
    }

    func testAnUnsentRenameBeatsTheAccount() {
        let store = CompanionStore(defaults: defaults)
        _ = store.settle(for: "a", account: pip)
        var renamed = pip
        renamed.name = "Doug"
        store.save(renamed)
        XCTAssertEqual(store.settle(for: "a", account: pip), renamed)
        store.markSynced()
        XCTAssertEqual(store.settle(for: "a", account: mort), mort)
    }

    func testSomeoneElseOnThisPhoneNeverTakesYourAlien() {
        let store = CompanionStore(defaults: defaults)
        store.save(pip)
        _ = store.settle(for: "a", account: nil)
        let theirs = store.settle(for: "b", account: nil)
        XCTAssertNotEqual(theirs.name, "Pip")
        XCTAssertFalse(theirs.name.isEmpty)
        XCTAssertEqual(store.owner, "b")
        XCTAssertEqual(store.settle(for: "a", account: pip), pip)
    }

    func testYouMeetEachCrewmatesAlienOnce() {
        let me = Member(id: "me", handle: "me", alien: pip)
        let sam = Member(id: "sam", handle: "sam", alien: mort)
        let jo = Member(id: "jo", handle: "jo")
        let met = MetAliensStore(defaults: defaults, userId: "me")
        XCTAssertEqual(met.strangers(in: [me, sam, jo]).map(\.id), ["sam"])
        met.meet(["sam"])
        XCTAssertTrue(met.strangers(in: [me, sam, jo]).isEmpty)
        let joLanded = Member(id: "jo", handle: "jo", alien: pip)
        XCTAssertEqual(met.strangers(in: [me, sam, joLanded]).map(\.id), ["jo"])
        XCTAssertEqual(MetAliensStore(defaults: defaults, userId: "you").strangers(in: [sam]).count, 1)
    }

    func testMembersDecodeWithNoAlienOrOneThisVersionCantDraw() throws {
        func member(_ alien: String) throws -> Member {
            try JSONDecoder().decode(Member.self, from: Data(#"{"id":"1","handle":"sam"\#(alien)}"#.utf8))
        }
        XCTAssertEqual(try member(#","alien":{"alien":"oneEye","coat":"moss","name":"Mort"}"#).alien, mort)
        XCTAssertNil(try member("").alien)
        XCTAssertNil(try member(#","alien":null"#).alien)
        XCTAssertNil(try member(#","alien":{"alien":"squid","coat":"moss","name":"Mort"}"#).alien)
    }

    @MainActor
    func testSigningInSendsYourAlienToYourAccount() async throws {
        MockURLProtocol.reset()
        MockURLProtocol.stub("POST", "/dev/login", status: 200, json: TestSupport.loginReadyJSON)
        MockURLProtocol.stub("PUT", "/me/alien", status: 200, json: #"{"alien":"noodle","coat":"grape","name":"Pip"}"#)
        let store = CompanionStore(defaults: defaults)
        store.save(pip)
        let app = AppModel(api: TestSupport.makeClient(), defaults: defaults)
        try await app.login(persona: .alex, adult: true)
        for _ in 0..<100 where store.unsynced { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(store.unsynced)
        XCTAssertEqual(app.companion, pip)
        XCTAssertFalse(app.reunited)
    }
}
