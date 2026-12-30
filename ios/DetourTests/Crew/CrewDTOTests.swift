import XCTest
@testable import Detour

final class CrewDTOTests: XCTestCase {
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    func testCrewListDecodesExactKeys() throws {
        let json = """
        {"crews":[{
          "id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
          "name":"Sunday walkers",
          "ownerId":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
          "members":[{"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","handle":"alex"}],
          "invites":[{"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","expiresAt":"2027-01-16T18:00:00.000Z"}],
          "plans":[]
        }]}
        """.data(using: .utf8)!

        let decoded = try decoder.decode(CrewListResponse.self, from: json)
        XCTAssertEqual(decoded.crews.count, 1)
        XCTAssertEqual(decoded.crews[0].name, "Sunday walkers")
        XCTAssertEqual(decoded.crews[0].members[0].handle, "alex")
        XCTAssertEqual(decoded.crews[0].invites[0].expiresAt, "2027-01-16T18:00:00.000Z")
        XCTAssertTrue(decoded.crews[0].plans.isEmpty)
    }

    func testNonOwnerCrewDecodesEmptyInvites() throws {
        let json = """
        {
          "id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
          "name":"Sunday walkers",
          "ownerId":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
          "members":[
            {"id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","handle":"alex"},
            {"id":"dddddddd-dddd-4ddd-8ddd-dddddddddddd","handle":"sam"}
          ],
          "invites":[],
          "plans":[]
        }
        """.data(using: .utf8)!

        let crew = try decoder.decode(Crew.self, from: json)
        XCTAssertTrue(crew.invites.isEmpty)
        XCTAssertEqual(crew.members.count, 2)
    }

    func testGrantRequiresUpdatedAtKeyEvenWhenNull() throws {
        let missing = """
        {"intervals":[]}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try decoder.decode(Grant.self, from: missing))

        let present = """
        {"intervals":[],"updatedAt":null}
        """.data(using: .utf8)!
        let grant = try decoder.decode(Grant.self, from: present)
        XCTAssertTrue(grant.intervals.isEmpty)
        XCTAssertNil(grant.updatedAt)
        XCTAssertFalse(CrewLogic.hasOptedIn(grant))
    }

    func testGrantDecodesIntervals() throws {
        let json = """
        {
          "intervals":[{"start":"2027-01-15T19:00:00.000Z","end":"2027-01-15T21:00:00.000Z"}],
          "updatedAt":"2027-01-15T18:00:00.000Z"
        }
        """.data(using: .utf8)!
        let grant = try decoder.decode(Grant.self, from: json)
        XCTAssertEqual(grant.intervals.count, 1)
        XCTAssertEqual(grant.updatedAt, "2027-01-15T18:00:00.000Z")
        XCTAssertTrue(CrewLogic.hasOptedIn(grant))
    }

    func testPlanRequiresNullableKeys() throws {
        let missingVote = """
        {
          "id":"11111111-1111-4111-8111-111111111111",
          "crewId":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
          "start":"2027-01-16T19:00:00.000Z",
          "end":"2027-01-16T20:00:00.000Z",
          "state":"poll",
          "options":[{"id":"22222222-2222-4222-8222-222222222222","label":"Campus lawn","votes":0}],
          "selectedOptionId":null,
          "myRsvp":null,
          "goingCount":0,
          "declinedCount":0,
          "freeCount":0
        }
        """.data(using: .utf8)!
        XCTAssertThrowsError(try decoder.decode(Plan.self, from: missingVote))
    }

    func testPlanDecodesNullVoteAndRSVPIndependently() throws {
        let json = """
        {
          "id":"11111111-1111-4111-8111-111111111111",
          "crewId":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
          "start":"2027-01-16T19:00:00.000Z",
          "end":"2027-01-16T20:00:00.000Z",
          "state":"poll",
          "options":[
            {"id":"22222222-2222-4222-8222-222222222222","label":"Campus lawn","votes":1},
            {"id":"33333333-3333-4333-8333-333333333333","label":"Marina walk","votes":0}
          ],
          "myVoteId":"22222222-2222-4222-8222-222222222222",
          "selectedOptionId":null,
          "myRsvp":null,
          "goingCount":0,
          "declinedCount":0,
          "freeCount":2
        }
        """.data(using: .utf8)!

        let plan = try decoder.decode(Plan.self, from: json)
        XCTAssertEqual(plan.myVoteId, "22222222-2222-4222-8222-222222222222")
        XCTAssertNil(plan.selectedOptionId)
        XCTAssertNil(plan.myRsvp)
        XCTAssertEqual(CrewLogic.votedOption(in: plan)?.label, "Campus lawn")
        XCTAssertNil(CrewLogic.rsvpStatus(in: plan))
        XCTAssertEqual(CrewLogic.participationSummary(in: plan), "Voted Campus lawn · No RSVP yet")
    }

    func testConfirmedPlanKeepsVoteSeparateFromRSVP() throws {
        let json = """
        {
          "id":"11111111-1111-4111-8111-111111111111",
          "crewId":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
          "start":"2027-01-16T19:00:00.000Z",
          "end":"2027-01-16T20:00:00.000Z",
          "state":"confirmed",
          "options":[
            {"id":"22222222-2222-4222-8222-222222222222","label":"Campus lawn","votes":1},
            {"id":"33333333-3333-4333-8333-333333333333","label":"Marina walk","votes":1}
          ],
          "myVoteId":"33333333-3333-4333-8333-333333333333",
          "selectedOptionId":"22222222-2222-4222-8222-222222222222",
          "myRsvp":"declined",
          "goingCount":1,
          "declinedCount":1,
          "freeCount":2
        }
        """.data(using: .utf8)!

        let plan = try decoder.decode(Plan.self, from: json)
        XCTAssertEqual(plan.myVoteId, "33333333-3333-4333-8333-333333333333")
        XCTAssertEqual(plan.selectedOptionId, "22222222-2222-4222-8222-222222222222")
        XCTAssertEqual(plan.myRsvp, "declined")
        XCTAssertEqual(CrewLogic.votedOption(in: plan)?.label, "Marina walk")
        XCTAssertEqual(CrewLogic.selectedOption(in: plan)?.label, "Campus lawn")
        XCTAssertEqual(CrewLogic.rsvpStatus(in: plan), .declined)
        XCTAssertEqual(CrewLogic.participationSummary(in: plan), "Voted Marina walk · RSVP declined")
    }

    func testSuggestionsDecodeEmptySlots() throws {
        let json = """
        {"memberCount":2,"respondedCount":1,"slots":[]}
        """.data(using: .utf8)!
        let decoded = try decoder.decode(SuggestionsResponse.self, from: json)
        XCTAssertEqual(decoded.memberCount, 2)
        XCTAssertEqual(decoded.respondedCount, 1)
        XCTAssertTrue(decoded.slots.isEmpty)
    }

    func testCreatedInviteDecodesTokenOnceShape() throws {
        let json = """
        {"id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","token":"abc123","expiresAt":"2027-01-16T18:00:00.000Z"}
        """.data(using: .utf8)!
        let invite = try decoder.decode(CreatedInvite.self, from: json)
        XCTAssertEqual(invite.token, "abc123")
    }

    func testRequestBodiesEncodeExactKeys() throws {
        let create = try jsonObject(CreateCrewBody(name: "Sunday walkers"))
        XCTAssertEqual(Set(create.keys), ["name"])

        let redeem = try jsonObject(RedeemInviteBody(token: "abc"))
        XCTAssertEqual(Set(redeem.keys), ["token"])

        let availability = try jsonObject(
            AvailabilityBody(intervals: [TimeIntervalDTO(start: "2027-01-15T19:00:00.000Z", end: "2027-01-15T20:00:00.000Z")])
        )
        XCTAssertEqual(Set(availability.keys), ["intervals"])

        let suggestions = try jsonObject(SuggestionsBody(minutes: 60))
        XCTAssertEqual(Set(suggestions.keys), ["minutes"])

        let plan = try jsonObject(CreatePlanBody(start: "2027-01-16T19:00:00.000Z", minutes: 60, options: ["Lawn", "Marina"]))
        XCTAssertEqual(Set(plan.keys), ["start", "minutes", "options"])

        let vote = try jsonObject(VoteBody(optionId: "22222222-2222-4222-8222-222222222222"))
        XCTAssertEqual(Set(vote.keys), ["optionId"])

        let confirm = try jsonObject(ConfirmBody(optionId: "22222222-2222-4222-8222-222222222222", expectedFreeCount: 2))
        XCTAssertEqual(Set(confirm.keys), ["optionId", "expectedFreeCount"])

        let rsvp = try jsonObject(RSVPBody(status: "going"))
        XCTAssertEqual(Set(rsvp.keys), ["status"])

        let report = try jsonObject(ReportBody(userId: "dddddddd-dddd-4ddd-8ddd-dddddddddddd", reason: "spam"))
        XCTAssertEqual(Set(report.keys), ["userId", "reason"])

        let block = try jsonObject(BlockBody(userId: "dddddddd-dddd-4ddd-8ddd-dddddddddddd"))
        XCTAssertEqual(Set(block.keys), ["userId"])

        let empty = try jsonObject(EmptyJSONBody())
        XCTAssertTrue(empty.isEmpty)
    }

    private func jsonObject(_ value: some Encodable) throws -> [String: Any] {
        let data = try encoder.encode(value)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }
}
