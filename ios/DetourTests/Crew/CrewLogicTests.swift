import XCTest
@testable import Detour

final class CrewLogicTests: XCTestCase {
    private let ownerId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
    private let memberId = "dddddddd-dddd-4ddd-8ddd-dddddddddddd"
    private let now = ISO8601DateFormatter.detour.date(from: "2027-01-15T18:00:00.000Z")!

    func testOwnerAndMemberRoles() {
        let crew = sampleCrew()
        XCTAssertTrue(CrewLogic.isOwner(crew, userId: ownerId))
        XCTAssertFalse(CrewLogic.isOwner(crew, userId: memberId))
        XCTAssertTrue(CrewLogic.canManageInvites(crew, userId: ownerId))
        XCTAssertFalse(CrewLogic.canManageInvites(crew, userId: memberId))
        XCTAssertTrue(CrewLogic.canCreatePlan(crew, userId: ownerId))
        XCTAssertFalse(CrewLogic.canCreatePlan(crew, userId: memberId))
        XCTAssertFalse(CrewLogic.canLeave(crew, userId: ownerId))
        XCTAssertTrue(CrewLogic.canLeave(crew, userId: memberId))
        XCTAssertEqual(CrewLogic.otherMembers(in: crew, userId: ownerId).map(\.handle), ["sam"])
    }

    func testNonOwnerSeesNoInviteControlsEvenIfInvitesPresent() {
        var crew = sampleCrew()
        crew.invites = [InviteInfo(id: "cccccccc-cccc-4ccc-8ccc-cccccccccccc", expiresAt: "2027-01-16T18:00:00.000Z")]
        XCTAssertFalse(CrewLogic.canManageInvites(crew, userId: memberId))
        XCTAssertTrue(crew.invites.isEmpty == false)
    }

    func testEmptyCrewNameAndReportRejected() {
        XCTAssertNil(CrewLogic.validatedCrewName("   "))
        XCTAssertEqual(CrewLogic.validatedCrewName("  Trail  "), "Trail")
        XCTAssertNil(CrewLogic.validatedCrewName(String(repeating: "a", count: 49)))
        XCTAssertNil(CrewLogic.validatedReportReason(""))
        XCTAssertEqual(CrewLogic.validatedReportReason("  rude  "), "rude")
        XCTAssertNil(CrewLogic.validatedInviteToken("  "))
    }

    func testPlanOptionsMustBeDistinctAndBounded() {
        XCTAssertNil(CrewLogic.validatedPlanOptions(["Lawn"]))
        XCTAssertEqual(CrewLogic.validatedPlanOptions([" Lawn ", "Marina"]), ["Lawn", "Marina"])
        XCTAssertNil(CrewLogic.validatedPlanOptions(["Lawn", "Lawn"]))
        XCTAssertNil(CrewLogic.validatedPlanOptions(["A", "B", "C", "D", "E", "F"]))
        XCTAssertNil(CrewLogic.validatedPlanOptions(["", "Marina"]))
    }

    func testVoteOpenWhilePollingBeforeStart() {
        let plan = samplePlan(state: "poll", start: "2027-01-16T19:00:00.000Z", vote: nil, rsvp: nil)
        XCTAssertTrue(CrewLogic.canVote(plan, now: now))
        XCTAssertFalse(CrewLogic.canRSVP(plan, now: now))
        XCTAssertTrue(CrewLogic.pollIsOpen(plan, now: now))
    }

    func testVoteClosesWhenPollStarts() {
        let plan = samplePlan(state: "poll", start: "2027-01-15T17:00:00.000Z", vote: nil, rsvp: nil)
        XCTAssertFalse(CrewLogic.canVote(plan, now: now))
        XCTAssertTrue(CrewLogic.planHasStarted(plan, now: now))
        XCTAssertFalse(CrewLogic.pollIsOpen(plan, now: now))
    }

    func testRSVPOpensOnlyAfterConfirmationAndBeforeStart() {
        let confirmed = samplePlan(
            state: "confirmed",
            start: "2027-01-16T19:00:00.000Z",
            vote: "22222222-2222-4222-8222-222222222222",
            rsvp: nil,
            selected: "22222222-2222-4222-8222-222222222222"
        )
        XCTAssertFalse(CrewLogic.canVote(confirmed, now: now))
        XCTAssertTrue(CrewLogic.canRSVP(confirmed, now: now))

        let started = samplePlan(
            state: "confirmed",
            start: "2027-01-15T17:00:00.000Z",
            vote: "22222222-2222-4222-8222-222222222222",
            rsvp: "going",
            selected: "22222222-2222-4222-8222-222222222222"
        )
        XCTAssertFalse(CrewLogic.canRSVP(started, now: now))
    }

    func testVoteAndRSVPRemainIndependent() {
        let votedOnly = samplePlan(
            state: "poll",
            start: "2027-01-16T19:00:00.000Z",
            vote: "22222222-2222-4222-8222-222222222222",
            rsvp: nil
        )
        XCTAssertEqual(CrewLogic.votedOption(in: votedOnly)?.label, "Campus lawn")
        XCTAssertNil(CrewLogic.rsvpStatus(in: votedOnly))

        let rsvpWithoutMatchingVote = samplePlan(
            state: "confirmed",
            start: "2027-01-16T19:00:00.000Z",
            vote: "33333333-3333-4333-8333-333333333333",
            rsvp: "going",
            selected: "22222222-2222-4222-8222-222222222222"
        )
        XCTAssertEqual(CrewLogic.votedOption(in: rsvpWithoutMatchingVote)?.label, "Marina walk")
        XCTAssertEqual(CrewLogic.selectedOption(in: rsvpWithoutMatchingVote)?.label, "Campus lawn")
        XCTAssertEqual(CrewLogic.rsvpStatus(in: rsvpWithoutMatchingVote), .going)
        XCTAssertEqual(
            CrewLogic.participationSummary(in: rsvpWithoutMatchingVote),
            "Voted Marina walk · RSVP going"
        )
    }

    func testHostCanConfirmOnlyOpenPoll() {
        let crew = sampleCrew()
        let open = samplePlan(state: "poll", start: "2027-01-16T19:00:00.000Z", vote: nil, rsvp: nil)
        XCTAssertTrue(CrewLogic.canConfirm(crew, userId: ownerId, plan: open, now: now))
        XCTAssertFalse(CrewLogic.canConfirm(crew, userId: memberId, plan: open, now: now))

        let confirmed = samplePlan(
            state: "confirmed",
            start: "2027-01-16T19:00:00.000Z",
            vote: nil,
            rsvp: nil,
            selected: "22222222-2222-4222-8222-222222222222"
        )
        XCTAssertFalse(CrewLogic.canConfirm(crew, userId: ownerId, plan: confirmed, now: now))
    }

    func testInitialsAndVisibleMembersUseRealHandles() {
        XCTAssertEqual(CrewLogic.initials(for: "alex"), "A")
        XCTAssertEqual(CrewLogic.initials(for: "  sam"), "S")
        XCTAssertEqual(CrewLogic.initials(for: ""), "?")

        let members = [
            Member(id: "1", handle: "alex"),
            Member(id: "2", handle: "sam"),
            Member(id: "3", handle: "jo"),
            Member(id: "4", handle: "riley"),
            Member(id: "5", handle: "kai")
        ]
        let visible = CrewLogic.visibleMembers(members, limit: 4)
        XCTAssertEqual(visible.shown.map(\.handle), ["alex", "sam", "jo", "riley"])
        XCTAssertEqual(visible.extra, 1)
    }

    func testOpenPollsAndUpcomingPlansIgnoreStartedItems() {
        var crew = sampleCrew()
        var open = samplePlan(state: "poll", start: "2027-01-16T19:00:00.000Z", vote: nil, rsvp: nil)
        open.id = "11111111-1111-4111-8111-111111111111"
        var startedPoll = samplePlan(state: "poll", start: "2027-01-15T17:00:00.000Z", vote: nil, rsvp: nil)
        startedPoll.id = "55555555-5555-4555-8555-555555555555"
        var confirmed = samplePlan(
            state: "confirmed",
            start: "2027-01-16T21:00:00.000Z",
            vote: nil,
            rsvp: nil,
            selected: "22222222-2222-4222-8222-222222222222"
        )
        confirmed.id = "44444444-4444-4444-8444-444444444444"
        crew.plans = [open, startedPoll, confirmed]

        XCTAssertEqual(CrewLogic.openPolls(in: crew, now: now).map(\.id), [open.id])
        XCTAssertEqual(CrewLogic.upcomingPlans(in: crew, now: now).map(\.id), [confirmed.id])
    }

    func testEmptyGrantIsNotOptIn() {
        let grant = CrewLogic.emptyGrant()
        XCTAssertTrue(grant.intervals.isEmpty)
        XCTAssertNil(grant.updatedAt)
        XCTAssertFalse(CrewLogic.hasOptedIn(grant))
    }

    func testFailureMappingForInviteExpiryAndOverlap() {
        XCTAssertEqual(
            CrewFailure.inviteInvalid.message,
            "This invite is no longer valid. Ask the host for a new one."
        )
        XCTAssertTrue(CrewFailure.blocked.accessRevoked)
        XCTAssertTrue(CrewFailure.notFound.accessRevoked)
        XCTAssertFalse(CrewFailure.overlapChanged.accessRevoked)
        XCTAssertFalse(CrewFailure.offline.accessRevoked)

        XCTAssertEqual(
            CrewFailure.from(APIError(status: 410, code: "invite_invalid", message: "Invite is invalid", retryAfter: nil)),
            .inviteInvalid
        )
        XCTAssertEqual(
            CrewFailure.from(APIError(status: 409, code: "overlap_changed", message: "Availability overlap changed", retryAfter: nil)),
            .overlapChanged
        )
        XCTAssertEqual(
            CrewFailure.from(APIError(status: 403, code: "blocked", message: "Blocked", retryAfter: nil)),
            .blocked
        )
        XCTAssertEqual(CrewFailure.from(TransportError.offline), .offline)
        XCTAssertEqual(
            CrewFailure.from(APIError(status: 429, code: "rate_limited", message: "Slow down", retryAfter: 12)),
            .other("Too many tries. Try again in 12 seconds.")
        )
    }

    func testCrewLimitCodesHaveShortMessages() {
        func failure(_ status: Int, _ code: String) -> CrewFailure {
            CrewFailure.from(APIError(status: status, code: code, message: "server words", retryAfter: nil))
        }
        XCTAssertEqual(failure(403, "crew_limit"), .crewLimit)
        XCTAssertEqual(failure(409, "crew_max"), .crewMax)
        XCTAssertEqual(failure(409, "crew_full"), .crewFull)
        XCTAssertEqual(CrewFailure.crewLimit.message, "You can be in one crew for now.")
        XCTAssertEqual(CrewFailure.crewMax.message, "You're already in 8 crews.")
        XCTAssertEqual(CrewFailure.crewFull.message, "That crew is full.")
        // A limit is not a lost crew, so nobody gets thrown back to the start.
        XCTAssertFalse(CrewFailure.crewLimit.accessRevoked)
        XCTAssertFalse(CrewFailure.crewFull.accessRevoked)
    }

    func testAddingACrewIsOpenLockedOrMaxed() {
        func state(pro: Bool, canCreate: Bool, total: Int) -> CrewAddState {
            CrewLogic.addState(CrewLimits(pro: pro, canCreate: canCreate, total: total, maxTotal: 8))
        }
        XCTAssertEqual(CrewLogic.addState(nil), .open)
        XCTAssertEqual(state(pro: false, canCreate: true, total: 0), .open)
        XCTAssertEqual(state(pro: false, canCreate: false, total: 1), .locked)
        XCTAssertEqual(state(pro: true, canCreate: true, total: 7), .open)
        XCTAssertEqual(state(pro: true, canCreate: false, total: 8), .maxed)
        XCTAssertEqual(state(pro: false, canCreate: false, total: 8), .maxed)
    }

    func testMemberCountAndFullCrew() {
        var crew = sampleCrew()
        XCTAssertEqual(CrewLogic.memberCountText(crew), "2 of 6")
        XCTAssertFalse(CrewLogic.isFull(crew))
        crew.maxMembers = 2
        XCTAssertTrue(CrewLogic.isFull(crew))
        // Pro can lapse on a big crew. Nobody is removed, and nobody new gets in.
        crew.maxMembers = 1
        XCTAssertEqual(CrewLogic.memberCountText(crew), "2 of 1")
        XCTAssertTrue(CrewLogic.isFull(crew))
    }

    private func sampleCrew() -> Crew {
        Crew(
            id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            name: "Sunday walkers",
            ownerId: ownerId,
            members: [
                Member(id: ownerId, handle: "alex"),
                Member(id: memberId, handle: "sam")
            ],
            invites: [],
            plans: []
        )
    }

    private func samplePlan(
        state: String,
        start: String,
        vote: String?,
        rsvp: String?,
        selected: String? = nil
    ) -> Plan {
        Plan(
            id: "11111111-1111-4111-8111-111111111111",
            crewId: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            start: start,
            end: "2027-01-16T20:00:00.000Z",
            state: state,
            options: [
                PlanOption(id: "22222222-2222-4222-8222-222222222222", label: "Campus lawn", votes: 1),
                PlanOption(id: "33333333-3333-4333-8333-333333333333", label: "Marina walk", votes: 1)
            ],
            myVoteId: vote,
            selectedOptionId: selected,
            myRsvp: rsvp,
            goingCount: rsvp == "going" ? 1 : 0,
            declinedCount: rsvp == "declined" ? 1 : 0,
            freeCount: 2
        )
    }
}

private extension ISO8601DateFormatter {
    static let detour: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}
