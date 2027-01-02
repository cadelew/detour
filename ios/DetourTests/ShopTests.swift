import XCTest
@testable import Detour

final class ShopTests: XCTestCase {
    private let bare = ShopLook(coat: .original)

    private func rules(coins: Int = 500, coats: [String] = [], items: [String] = [],
                       worn: ShopLook = ShopLook(coat: .original),
                       coatPrices: [String: Int] = ["moss": 60, "bubblegum": 80, "mint": 100, "grape": 120],
                       itemPrices: [String: Int] = ["beanie": 40, "cap": 60, "flower": 80, "crown": 240,
                                                    "round": 40, "shades": 80, "hearts": 100, "stars": 140,
                                                    "scarf": 50, "bow": 60, "bandana": 70, "medal": 160]) -> ShopRules {
        ShopRules(wallet: Wallet(coins: coins, xp: 0, ownedCoats: coats, coatPrices: coatPrices,
                                 ownedItems: items, itemPrices: itemPrices), worn: worn)
    }

    // MARK: Trying on

    func testTapPutsOnThenTakesOff() {
        let on = bare.tapping(.hat(.cap), worn: bare)
        XCTAssertEqual(on.outfit.hat, .cap)
        XCTAssertEqual(on.tapping(.hat(.cap), worn: bare), bare)
        XCTAssertEqual(on.tapping(.hat(.crown), worn: bare).outfit.hat, .crown)
    }

    func testSlotsMixFreely() {
        let look = bare.wearing(.coat(.moss)).wearing(.hat(.beanie)).wearing(.glasses(.stars)).wearing(.neck(.bow))
        XCTAssertEqual(look, ShopLook(coat: .moss, outfit: Outfit(hat: .beanie, glasses: .stars, neck: .bow)))
        XCTAssertEqual(look.tapping(.glasses(.stars), worn: bare).outfit, Outfit(hat: .beanie, neck: .bow))
        XCTAssertEqual(look.tapping(.neck(.bow), worn: bare).outfit, Outfit(hat: .beanie, glasses: .stars))
    }

    func testCoatNeverComesOff() {
        let worn = ShopLook(coat: .grape)
        let tried = worn.tapping(.coat(.mint), worn: worn)
        XCTAssertEqual(tried.coat, .mint)
        XCTAssertEqual(tried.tapping(.coat(.mint), worn: worn).coat, .grape)
        XCTAssertEqual(worn.tapping(.coat(.grape), worn: worn), worn)
    }

    func testDropNeverTakesOff() {
        let look = bare.wearing(.hat(.cap))
        XCTAssertEqual(look.wearing(.hat(.cap)), look)
    }

    // MARK: The button

    func testSameAsWornIsWearing() {
        XCTAssertEqual(rules().action(for: bare), .wearing)
    }

    func testEverythingOwnedIsWear() {
        let rules = rules(coins: 0, coats: ["moss"], items: ["cap"])
        XCTAssertEqual(rules.action(for: bare.wearing(.coat(.moss)).wearing(.hat(.cap))), .wear)
    }

    func testTakingOffAWornPieceIsWear() {
        let worn = ShopLook(coat: .original, outfit: Outfit(hat: .crown))
        let rules = rules(coins: 0, worn: worn)
        XCTAssertEqual(rules.action(for: worn.tapping(.hat(.crown), worn: worn)), .wear)
    }

    func testOnlyUnownedPiecesAreCharged() {
        let worn = ShopLook(coat: .grape, outfit: Outfit(glasses: .round))
        let rules = rules(items: ["cap"], worn: worn)
        let look = worn.wearing(.hat(.cap)).wearing(.neck(.medal))
        XCTAssertEqual(rules.action(for: look), .buy(items: ["medal"], total: 160))
        XCTAssertEqual(rules.action(for: look.wearing(.coat(.moss)).wearing(.glasses(.hearts))),
                       .buy(items: ["moss", "hearts", "medal"], total: 320))
    }

    func testExactCoinsBuysAndOneShortSaves() {
        let look = bare.wearing(.coat(.moss)).wearing(.hat(.beanie))
        XCTAssertEqual(rules(coins: 100).action(for: look), .buy(items: ["moss", "beanie"], total: 100))
        XCTAssertEqual(rules(coins: 99).action(for: look), .save(total: 100, coins: 99))
    }

    func testOriginalCoatIsFree() {
        let worn = ShopLook(coat: .moss)
        let rules = rules(coins: 0, worn: worn, coatPrices: [:])
        XCTAssertTrue(rules.owns(.coat(.original)))
        XCTAssertEqual(rules.price(.coat(.original)), 0)
        XCTAssertEqual(rules.action(for: ShopLook(coat: .original)), .wear)
    }

    func testUnknownPriceIsNeverFree() {
        let rules = rules(coins: 10_000, coatPrices: [:], itemPrices: ["cap": 60])
        XCTAssertNil(rules.price(.coat(.mint)))
        XCTAssertNil(rules.price(.hat(.crown)))
        XCTAssertEqual(rules.action(for: bare.wearing(.coat(.mint))), .unavailable)
        XCTAssertEqual(rules.action(for: bare.wearing(.hat(.cap)).wearing(.neck(.bow))), .unavailable)
    }

    func testOlderServerShowsCoatsOnly() {
        XCTAssertEqual(rules(itemPrices: [:]).slots, [.coat])
        XCTAssertEqual(rules().slots, ShopSlot.allCases)
    }

    // MARK: Shuffle

    func testShuffleChangesSomethingAndOnlyUsesPricedThings() {
        let rules = rules(coins: 0, coatPrices: ["moss": 60], itemPrices: ["cap": 60])
        var random = SystemRandomNumberGenerator()
        var look = bare
        for _ in 0..<50 {
            let next = rules.shuffle(from: look, using: &random)
            XCTAssertNotEqual(next, look)
            XCTAssertTrue([.original, .moss].contains(next.coat))
            XCTAssertTrue(next.outfit.hat == nil || next.outfit.hat == .cap)
            XCTAssertNil(next.outfit.glasses)
            XCTAssertNil(next.outfit.neck)
            look = next
        }
    }

    func testShuffleOnAnOlderServerLeavesClothesOff() {
        var random = SystemRandomNumberGenerator()
        XCTAssertEqual(rules(itemPrices: [:]).shuffle(from: bare, using: &random).outfit, Outfit.none)
    }

    func testEveryIdIsUnique() {
        let ids = ShopSlot.allCases.flatMap { ShopItem.all(in: $0) }.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }
}
