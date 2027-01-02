import XCTest
@testable import Detour

final class FriendsLogicTests: XCTestCase {
    private let decoder = JSONDecoder()

    private func person(
        _ id: String,
        _ relation: Person.Relation = .friend,
        crews: [String] = [],
        alien: String? = nil
    ) -> Person {
        Person(
            id: id,
            handle: "\(id)_handle",
            alien: alien.map { Companion(alien: .sunny, coat: .mint, name: $0) },
            relation: relation,
            crewIds: crews
        )
    }

    private func crew(_ id: String, owner: String, members: [String]) -> Crew {
        Crew(
            id: id,
            name: id,
            ownerId: owner,
            members: members.map { Member(id: $0, handle: $0) },
            invites: [],
            plans: []
        )
    }

    // MARK: - Filtering

    func testFilterMatchesUsernameOrAlienName() {
        let people = [person("maya", alien: "Pickle"), person("theo", alien: "Waffles"), person("ren")]
        XCTAssertEqual(FriendsLogic.filtered(people, query: "").map(\.id), ["maya", "theo", "ren"])
        XCTAssertEqual(FriendsLogic.filtered(people, query: " @MAY ").map(\.id), ["maya"])
        XCTAssertEqual(FriendsLogic.filtered(people, query: "waff").map(\.id), ["theo"])
        XCTAssertTrue(FriendsLogic.filtered(people, query: "zzz").isEmpty)
    }

    // MARK: - Card action

    func testHostedCrewMakesAPlanBeforeVisiting() {
        let mine = crew("mine", owner: "me", members: ["me", "a"])
        let theirs = crew("theirs", owner: "a", members: ["me", "a"])
        XCTAssertEqual(
            FriendsLogic.cardAction(for: person("a"), crews: [theirs, mine], userId: "me"),
            .plan([mine])
        )
        XCTAssertEqual(
            FriendsLogic.cardAction(for: person("a"), crews: [theirs], userId: "me"),
            .visit([theirs])
        )
    }

    func testWithoutASharedCrewTheRelationDecides() {
        let other = crew("other", owner: "me", members: ["me"])
        let expected: [(Person.Relation, FriendsLogic.CardAction)] = [
            (.friend, .invite), (.none, .add), (.incoming, .accept), (.outgoing, .requested),
        ]
        for (relation, action) in expected {
            XCTAssertEqual(FriendsLogic.cardAction(for: person("a", relation), crews: [other], userId: "me"), action)
        }
    }

    // MARK: - Merging

    func testAcceptingMovesARequestIntoTheList() {
        let before = FriendsResponse(incoming: [person("a", .incoming)])
        let after = FriendsLogic.merging(person("a", .friend), into: before)
        XCTAssertTrue(after.incoming.isEmpty)
        XCTAssertEqual(after.people, [person("a", .friend)])
    }

    func testUnfriendingKeepsCrewmatesOnly() {
        let before = FriendsResponse(people: [person("a"), person("b", crews: ["c"])])
        var after = FriendsLogic.merging(person("a", .none), into: before)
        after = FriendsLogic.merging(person("b", .none, crews: ["c"]), into: after)
        XCTAssertEqual(after.people, [person("b", .none, crews: ["c"])])
    }

    func testAskingAddsAnOutgoingRequestOnce() {
        let once = FriendsLogic.merging(person("a", .outgoing), into: FriendsResponse())
        let twice = FriendsLogic.merging(person("a", .outgoing), into: once)
        XCTAssertEqual(twice.outgoing, [person("a", .outgoing)])
        XCTAssertTrue(twice.people.isEmpty)
    }

    func testRemovingClearsEveryList() {
        let before = FriendsResponse(
            people: [person("a")],
            incoming: [person("a", .incoming)],
            outgoing: [person("a", .outgoing)]
        )
        XCTAssertEqual(FriendsLogic.removing("a", from: before), FriendsResponse())
    }

    // MARK: - Usernames

    func testUsernameRules() {
        XCTAssertTrue(FriendsLogic.isValidUsername("sam_99"))
        XCTAssertTrue(FriendsLogic.isValidUsername("abc"))
        XCTAssertFalse(FriendsLogic.isValidUsername("ab"))
        XCTAssertFalse(FriendsLogic.isValidUsername(String(repeating: "a", count: 21)))
        XCTAssertFalse(FriendsLogic.isValidUsername("Sam"))
        XCTAssertFalse(FriendsLogic.isValidUsername("guest_1234abcd"))
        XCTAssertFalse(FriendsLogic.isValidUsername("shit_head"))
        XCTAssertNil(FriendsLogic.usernameError("ab"))
        XCTAssertNotNil(FriendsLogic.usernameError("guest_me"))
        XCTAssertEqual(FriendsLogic.usernameError("shit_head"), NameFilter.rejection)
    }

    func testSearchCleaningDropsTheAt() {
        XCTAssertEqual(FriendsSearch.cleaned("@Sam.W_1"), "samw_1")
    }

    // MARK: - Decoding

    func testPersonToleratesUnknownAlienAndRelation() throws {
        let json = """
        {"id":"a","handle":"sam","alien":{"alien":"blob","coat":"mint","name":"Blip"},"relation":"frenemy","crewIds":["c"]}
        """.data(using: .utf8)!
        let decoded = try decoder.decode(Person.self, from: json)
        XCTAssertNil(decoded.alien)
        XCTAssertEqual(decoded.relation, Person.Relation.none)
        XCTAssertEqual(decoded.crewIds, ["c"])
    }

    func testFriendsResponseDecodes() throws {
        let json = """
        {"people":[{"id":"a","handle":"sam","alien":{"alien":"noodle","coat":"grape","name":"Mort"},"relation":"friend","crewIds":[]}],
         "incoming":[{"id":"b","handle":"ren","alien":null,"relation":"incoming","crewIds":[]}],
         "outgoing":[]}
        """.data(using: .utf8)!
        let decoded = try decoder.decode(FriendsResponse.self, from: json)
        XCTAssertEqual(decoded.people.first?.alien?.name, "Mort")
        XCTAssertEqual(decoded.incoming.first?.relation, .incoming)
        XCTAssertTrue(decoded.outgoing.isEmpty)
    }

    func testCrewListDecodesWithAndWithoutLimits() throws {
        let old = """
        {"crews":[{"id":"c","name":"Walkers","ownerId":"a","members":[],"invites":[],"plans":[]}]}
        """.data(using: .utf8)!
        let before = try decoder.decode(CrewListResponse.self, from: old)
        XCTAssertNil(before.limits)
        XCTAssertEqual(before.crews.first?.pro, false)
        XCTAssertEqual(before.crews.first?.maxMembers, 6)

        let new = """
        {"crews":[{"id":"c","name":"Walkers","ownerId":"a","members":[],"invites":[],"plans":[],"pro":true,"maxMembers":12}],
         "limits":{"pro":false,"canCreate":true,"total":1,"maxTotal":8}}
        """.data(using: .utf8)!
        let after = try decoder.decode(CrewListResponse.self, from: new)
        XCTAssertEqual(after.limits, CrewLimits(pro: false, canCreate: true, total: 1, maxTotal: 8))
        XCTAssertEqual(after.crews.first?.pro, true)
        XCTAssertEqual(after.crews.first?.maxMembers, 12)
    }

    func testAMissingPersonIsNotCalledACrew() {
        let missing = APIError(status: 404, code: "not_found", message: "Person not found")
        XCTAssertEqual(FriendsLogic.message(for: missing), "Couldn't find them.")
    }

    // MARK: - Profiles and streaks

    func testProfileDecodesWithItsPerson() throws {
        let json = """
        {"id":"maya","handle":"maya","alien":null,"relation":"friend","crewIds":[],
         "friendStreak":{"current":3,"longest":5,"youDone":true,"theyDone":false,"today":"2027-01-15",
                         "days":[{"day":"2027-01-14","kind":"quest"}]},
         "joinedAt":"2026-10-01T10:00:00.000Z","friendsSince":"2026-12-01T10:00:00.000Z",
         "xp":600,"quests":8,"streak":{"current":4,"longest":9,"doneToday":false}}
        """
        let profile = try decoder.decode(PersonProfile.self, from: Data(json.utf8))
        XCTAssertEqual(profile.person.friendStreak?.current, 3)
        XCTAssertEqual(profile.person.friendStreak?.doneToday, false)
        XCTAssertEqual(profile.streak.longest, 9)
        XCTAssertTrue(profile.person.hasProfile)
        XCTAssertFalse(person("ren", .incoming).hasProfile)
        XCTAssertTrue(person("ren", .none, crews: ["a"]).hasProfile)
    }

    func testStreakListIsFriendsOnlyLongestFirst() {
        func friend(_ id: String, _ days: Int) -> Person {
            var friend = person(id)
            friend.friendStreak = FriendStreak(current: days, longest: days, youDone: false, theyDone: false, today: "2027-01-15", days: [])
            return friend
        }
        let people = [friend("a", 1), person("crewmate", .none, crews: ["x"]), friend("c", 7), friend("b", 7)]
        XCTAssertEqual(FriendsLogic.byStreak(people).map(\.id), ["b", "c", "a"])
    }

    func testTimeSinceUsesTheBiggestUnit() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: "en_US")
        let now = WireDate.parse("2027-01-15T18:00:00.000Z")!
        func since(_ iso: String) -> String? { FriendsLogic.timeSince(iso, now: now, calendar: calendar) }
        XCTAssertEqual(since("2027-01-15T17:00:00.000Z"), "1 day")
        XCTAssertEqual(since("2027-01-03T23:00:00.000Z"), "12 days")
        XCTAssertEqual(since("2026-10-10T10:00:00.000Z"), "3 months")
        XCTAssertEqual(since("2025-01-10T10:00:00.000Z"), "2 years")
        XCTAssertNil(since("nope"))
    }
}
