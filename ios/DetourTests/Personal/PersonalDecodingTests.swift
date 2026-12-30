import XCTest
@testable import Detour

final class PersonalDecodingTests: XCTestCase {
    func testTodayFeedDecodesActiveSessionAndTotalXP() throws {
        let json = """
        {
          "quests": [\(Self.questJSON)],
          "active": {
            "id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            "quest": \(Self.questJSON),
            "acceptedAt": "2027-01-15T18:00:00.000Z",
            "expiresAt": "2027-01-15T20:00:00.000Z"
          },
          "totalXP": 50
        }
        """.data(using: .utf8)!

        let feed = try JSONDecoder().decode(TodayFeed.self, from: json)
        XCTAssertEqual(feed.quests.count, 1)
        XCTAssertEqual(feed.quests[0].id, "10000000-0000-4000-8000-000000000001")
        XCTAssertEqual(feed.quests[0].costCents, 0)
        XCTAssertEqual(feed.quests[0].xp, 50)
        XCTAssertEqual(feed.active?.id, "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")
        XCTAssertEqual(feed.active?.quest.title, "Campus lawn sit")
        XCTAssertEqual(feed.totalXP, 50)
    }

    func testTodayFeedRequiresNullableActiveKey() throws {
        let missing = """
        {"quests":[],"totalXP":0}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(TodayFeed.self, from: missing))

        let nullActive = """
        {"quests":[],"active":null,"totalXP":0}
        """.data(using: .utf8)!
        let feed = try JSONDecoder().decode(TodayFeed.self, from: nullActive)
        XCTAssertNil(feed.active)
        XCTAssertEqual(feed.totalXP, 0)
    }

    func testQuestCatalogAndDetailPayloads() throws {
        let catalog = try JSONDecoder().decode(
            QuestCatalog.self,
            from: Data("{\"quests\":[\(Self.questJSON)]}".utf8)
        )
        XCTAssertEqual(catalog.quests.first?.place, "Sather Lawn")
        XCTAssertEqual(catalog.quests.first?.distanceM, Optional(0))
        XCTAssertEqual(catalog.quests.first?.stepFree, true)

        let quest = try JSONDecoder().decode(Quest.self, from: Data(Self.questJSON.utf8))
        XCTAssertEqual(try XCTUnwrap(quest.lat), 37.8719, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(quest.lng), -122.2585, accuracy: 0.0001)
        XCTAssertEqual(quest.reason, "Fits your free window and your outdoor interests")
        XCTAssertFalse(quest.isPortable)
    }

    func testPortableQuestDecodesRequiredNullCoordinates() throws {
        let quest = try JSONDecoder().decode(Quest.self, from: Data(Self.portableQuestJSON.utf8))
        XCTAssertNil(quest.lat)
        XCTAssertNil(quest.lng)
        XCTAssertNil(quest.distanceM)
        XCTAssertEqual(quest.place, "Anywhere")
        XCTAssertEqual(quest.minutes, 15)
        XCTAssertEqual(quest.totalMinutes, 15)
        XCTAssertTrue(quest.isPortable)
        XCTAssertNil(quest.coordinate)
    }

    func testQuestRequiresNullableCoordinateKeys() throws {
        let missingLat = Self.portableQuestJSON.replacingOccurrences(of: "\"lat\": null,", with: "")
        XCTAssertThrowsError(try JSONDecoder().decode(Quest.self, from: Data(missingLat.utf8)))

        let missingDistance = Self.portableQuestJSON.replacingOccurrences(of: "\"distanceM\": null,", with: "")
        XCTAssertThrowsError(try JSONDecoder().decode(Quest.self, from: Data(missingDistance.utf8)))
    }

    func testPortableQuestRoundTripKeepsNulls() throws {
        let quest = try JSONDecoder().decode(Quest.self, from: Data(Self.portableQuestJSON.utf8))
        let encoded = try JSONEncoder().encode(quest)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertTrue(object["lat"] is NSNull)
        XCTAssertTrue(object["lng"] is NSNull)
        XCTAssertTrue(object["distanceM"] is NSNull)
        let decoded = try JSONDecoder().decode(Quest.self, from: encoded)
        XCTAssertEqual(decoded, quest)
    }

    func testCompleteOutcomeAndMemoryJournal() throws {
        let complete = """
        {
          "memory": \(Self.memoryJSON),
          "totalXP": 50
        }
        """.data(using: .utf8)!
        let outcome = try JSONDecoder().decode(CompleteOutcome.self, from: complete)
        XCTAssertEqual(outcome.memory.method, "self")
        XCTAssertEqual(outcome.memory.xpAwarded, 50)
        XCTAssertEqual(outcome.totalXP, 50)

        let journal = try JSONDecoder().decode(
            MemoryJournal.self,
            from: Data("{\"memories\":[\(Self.memoryJSON)]}".utf8)
        )
        XCTAssertEqual(journal.memories.first?.sessionId, "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")
        XCTAssertEqual(journal.memories.first?.questId, "10000000-0000-4000-8000-000000000001")
    }

    func testRecapRequiresNullableTopCategory() throws {
        let missing = """
        {"month":"2027-01","count":0,"xp":0}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(RecapSummary.self, from: missing))

        let empty = try JSONDecoder().decode(
            RecapSummary.self,
            from: Data("{\"month\":\"2027-01\",\"count\":0,\"xp\":0,\"topCategory\":null}".utf8)
        )
        XCTAssertNil(empty.topCategory)

        let filled = try JSONDecoder().decode(
            RecapSummary.self,
            from: Data("{\"month\":\"2027-01\",\"count\":2,\"xp\":50,\"topCategory\":\"outdoors\"}".utf8)
        )
        XCTAssertEqual(filled.topCategory, "outdoors")
        XCTAssertEqual(filled.month, "2027-01")
    }

    func testCompleteBodyEncodesSelfMethod() throws {
        let data = try JSONEncoder().encode(CompleteBody(method: "self"))
        let object = try JSONSerialization.jsonObject(with: data) as? [String: String]
        XCTAssertEqual(object, ["method": "self"])
    }

    private static let questJSON = """
    {
      "id": "10000000-0000-4000-8000-000000000001",
      "title": "Campus lawn sit",
      "description": "Sit on the lawn and look around.",
      "category": "outdoors",
      "place": "Sather Lawn",
      "lat": 37.8719,
      "lng": -122.2585,
      "minutes": 15,
      "totalMinutes": 20,
      "distanceM": 0,
      "costCents": 0,
      "minParty": 1,
      "maxParty": 1,
      "stepFree": true,
      "safety": "Stay on public paths.",
      "xp": 50,
      "reason": "Fits your free window and your outdoor interests"
    }
    """

    private static let portableQuestJSON = """
    {
      "id": "20000000-0000-4000-8000-000000000015",
      "title": "Photograph three shapes from one spot",
      "description": "Stay where you are and photograph three shapes.",
      "category": "creative",
      "place": "Anywhere",
      "lat": null,
      "lng": null,
      "minutes": 15,
      "totalMinutes": 15,
      "distanceM": null,
      "costCents": 0,
      "minParty": 1,
      "maxParty": 1,
      "stepFree": true,
      "safety": "Stay aware of your surroundings.",
      "xp": 40,
      "reason": "Fits a 15-minute window"
    }
    """

    private static let memoryJSON = """
    {
      "id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
      "sessionId": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      "questId": "10000000-0000-4000-8000-000000000001",
      "title": "Campus lawn sit",
      "category": "outdoors",
      "place": "Sather Lawn",
      "completedAt": "2027-01-15T18:20:00.000Z",
      "xpAwarded": 50,
      "method": "self"
    }
    """
}
