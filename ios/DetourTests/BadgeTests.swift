import XCTest
@testable import Detour

final class BadgeTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testBadgesDecodeEarnedAndUnfinished() throws {
        let badges = try decode(BadgesResponse.self, """
        {"badges":[
          {"id":"food","kind":"category","title":"Food","earnedAt":"2027-01-01T12:00:00.000Z","have":1,"need":1},
          {"id":"quests-5","kind":"quests","title":"5 quests","earnedAt":null,"have":2,"need":5},
          {"id":"places-10","kind":"places","title":"10 places","earnedAt":null,"have":4,"need":10}
        ]}
        """).badges
        XCTAssertEqual(badges.map(\.id), ["food", "quests-5", "places-10"])
        XCTAssertEqual(badges.map(\.earned), [true, false, false])
        XCTAssertNotNil(badges[0].earnedAt.flatMap(WireDate.parse))
        XCTAssertEqual(badges[2].progress, 0.4, accuracy: 0.001)
    }

    func testRaceDecodesAnAlienItCannotDrawAsNone() throws {
        let race = try decode(AdventurousRace.self, """
        {"endsAt":"2027-01-04T00:00:00.000Z","champions":["b"],"standings":[
          {"id":"a","handle":"ana","alien":{"alien":"from-the-future","coat":"moss","name":"Zed"},"score":3,"categories":2,"quests":1,"you":false},
          {"id":"b","handle":"bo","alien":null,"score":0,"categories":0,"quests":0,"you":true}
        ]}
        """)
        XCTAssertNotNil(race.ends)
        XCTAssertNil(race.standings[0].alien)
        XCTAssertNil(race.standings[1].alien)
        XCTAssertEqual(race.champions, ["b"])
        XCTAssertEqual(race.standings[0].quests, 1)
        XCTAssertEqual(race.standings.map(\.score), [3, 0])
    }

    func testTimeLeft() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func left(_ seconds: TimeInterval) -> String {
            AdventurousBoard.timeLeft(until: now.addingTimeInterval(seconds), now: now)
        }
        XCTAssertEqual(left(3 * 86_400 + 5), "3d left")
        XCTAssertEqual(left(86_399), "23h left")
        XCTAssertEqual(left(3_599), "59m left")
        XCTAssertEqual(left(20), "1m left")
        XCTAssertEqual(left(0), "Ending now")
        XCTAssertEqual(left(-10), "Ending now")
    }

    private func standings(_ count: Int, you: Int) -> [AdventurousRace.Standing] {
        (0..<count).map {
            .init(id: "\($0)", handle: "h\($0)", alien: nil, score: count - $0, categories: 0, quests: 0, you: $0 == you)
        }
    }

    func testTopFivePlusYou() {
        XCTAssertEqual(AdventurousBoard.shown(standings(8, you: 7)).map(\.id), ["0", "1", "2", "3", "4", "7"])
        XCTAssertEqual(AdventurousBoard.shown(standings(8, you: 2)).map(\.id), ["0", "1", "2", "3", "4"])
        XCTAssertEqual(AdventurousBoard.shown(standings(2, you: 1)).map(\.id), ["0", "1"])
    }

    func testTrackProgress() {
        XCTAssertEqual(AdventurousBoard.progress(0, best: 0), 0)
        XCTAssertEqual(AdventurousBoard.progress(2, best: 4), 0.5)
        XCTAssertEqual(AdventurousBoard.progress(4, best: 4), 1)
    }
}
