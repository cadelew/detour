import XCTest
@testable import Detour

final class OutfitTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private let dressed = Companion(alien: .noodle, coat: .grape, name: "Pip", outfit: Outfit(hat: .crown, glasses: .stars, neck: .medal))

    override func setUp() {
        suite = "app.detour.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        MockURLProtocol.reset()
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func decode<Value: Decodable>(_ json: String) throws -> Value {
        try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testRoundTrip() throws {
        XCTAssertEqual(try JSONDecoder().decode(Companion.self, from: JSONEncoder().encode(dressed)), dressed)
        XCTAssertEqual(dressed.outfit.items, ["crown", "stars", "medal"])
        XCTAssertEqual(dressed.look.outfit, dressed.outfit)
    }

    func testEmptySlotsAreSentAsNulls() throws {
        let sent = try object(JSONEncoder().encode(Companion(alien: .sunny, coat: .original, name: "Pip")))
        let outfit = try XCTUnwrap(sent["outfit"] as? [String: Any])
        XCTAssertEqual(Set(outfit.keys), ["hat", "glasses", "neck"])
        XCTAssertTrue(outfit.values.allSatisfy { $0 is NSNull })
    }

    func testAMissingOutfitIsNothingWorn() throws {
        let saved: Companion = try decode(#"{"alien":"oneEye","coat":"moss","name":"Mort"}"#)
        XCTAssertEqual(saved.outfit, Outfit.none)
        XCTAssertEqual(saved.name, "Mort")
    }

    func testAnUnknownWearableEmptiesOnlyItsSlot() throws {
        let saved: Companion = try decode(#"{"alien":"oneEye","coat":"moss","name":"Mort","outfit":{"hat":"fez","glasses":"round","neck":"cap"}}"#)
        XCTAssertEqual(saved.outfit, Outfit(glasses: .round))
        XCTAssertThrowsError(try decode(#"{"alien":"squid","coat":"moss","name":"Mort"}"#) as Companion)
    }

    func testTheWalletManagesWithoutWearables() throws {
        let wallet: Wallet = try decode(#"{"coins":5,"xp":9,"ownedCoats":[],"coatPrices":{"moss":60}}"#)
        XCTAssertEqual(wallet.ownedItems, [])
        XCTAssertEqual(wallet.itemPrices, [:])
    }

    func testSettlingKeepsTheOutfit() {
        let store = CompanionStore(defaults: defaults)
        store.save(dressed)
        XCTAssertEqual(store.settle(for: "a", account: nil), dressed)
        XCTAssertEqual(store.companion, dressed)
        store.markSynced()
        var changed = dressed
        changed.outfit.hat = .beanie
        XCTAssertEqual(store.settle(for: "a", account: changed), changed)
        changed.outfit.neck = nil
        store.save(changed)
        XCTAssertTrue(store.unsynced)
        XCTAssertEqual(store.settle(for: "a", account: dressed), changed)
    }

    @MainActor
    func testRenamingAndRecoloringKeepTheOutfit() {
        CompanionStore(defaults: defaults).save(dressed)
        let app = AppModel(api: TestSupport.makeClient(), defaults: defaults)
        app.renameCompanion("Doug")
        app.recolorCompanion(.mint)
        XCTAssertEqual(app.companion?.outfit, dressed.outfit)
        app.dress(coat: .moss, outfit: Outfit(hat: .cap))
        XCTAssertEqual(app.companion, Companion(alien: .noodle, coat: .moss, name: "Doug", outfit: Outfit(hat: .cap)))
        XCTAssertEqual(CompanionStore(defaults: defaults).companion, app.companion)
    }

    @MainActor
    func testBuyingSendsTheItemsTogether() async throws {
        MockURLProtocol.stub("POST", "/shop/buy", status: 200,
                             json: #"{"coins":1,"xp":0,"ownedCoats":["moss"],"coatPrices":{},"ownedItems":["cap"],"itemPrices":{"cap":60}}"#)
        let stats = PlayerStats()
        try await stats.buy(items: ["moss", "cap"], api: TestSupport.makeClient())
        let request = try XCTUnwrap(MockURLProtocol.recordedRequests().first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/shop/buy")
        let body = try object(XCTUnwrap(request.httpBody))
        XCTAssertEqual(Set(body.keys), ["items"])
        XCTAssertEqual(body["items"] as? [String], ["moss", "cap"])
        XCTAssertEqual(stats.wallet?.ownedItems, ["cap"])
        XCTAssertEqual(stats.wallet?.itemPrices, ["cap": 60])
    }
}
