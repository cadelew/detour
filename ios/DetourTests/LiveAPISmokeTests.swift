import XCTest
@testable import Detour

final class LiveAPISmokeTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try await IsolatedSmoke.skipUnlessReady()
        try await IsolatedSmoke.resetPersonas()
    }

    func testDenRoundTripAgainstIsolatedLocalAPI() async throws {
        let alex = try await signIn("alex")
        let sam = try await signIn("sam")
        let crew = try await CrewAPI.create(api: alex, name: "Porch Goblins")
        let invite = try await CrewAPI.createInvite(api: alex, crewId: crew.id)
        _ = try await CrewAPI.redeem(api: sam, token: invite.token)

        let catalog: QuestCatalog = try await PersonalAPI.quests(alex)
        let quest = try XCTUnwrap(catalog.quests.first)
        let session = try await PersonalAPI.accept(alex, questId: quest.id, key: UUID().uuidString.lowercased())
        let memory = try await PersonalAPI.complete(alex, sessionId: session.id).memory
        let photo = try DenLogic.uploadJPEG(from: XCTUnwrap(UIImage(named: "DetourFood")?.jpegData(compressionQuality: 1)))
        let shared = try await DenAPI.share(
            api: alex, crewId: crew.id, memoryId: memory.id, caption: "It was a croissant.", photo: photo
        )
        XCTAssertEqual(shared.energy, 20)
        let lore = try XCTUnwrap(shared.lore.first)

        let samPhoto = try await DenAPI.photo(api: sam, loreId: lore.id)
        XCTAssertNotNil(UIImage(data: samPhoto))
        let voted = try await DenAPI.voteCanon(api: sam, loreId: lore.id)
        XCTAssertEqual(voted.lore.first?.canon, true)
        XCTAssertEqual(voted.energy, 30)
        let removed = try await DenAPI.remove(api: alex, loreId: lore.id)
        XCTAssertTrue(removed.lore.isEmpty)
        XCTAssertEqual(removed.energy, 30)
    }

    private func signIn(_ persona: String) async throws -> APIClient {
        let client = APIClient(baseURL: IsolatedSmoke.baseURL)
        let login: DevLoginResponse = try await client.send(
            "POST", "/dev/login", body: DevLoginRequest(persona: persona, adult: true)
        )
        client.setToken(login.token)
        var profile = Profile.defaults
        profile.handle = persona
        let _: Me = try await client.send("PUT", "/me", body: profile)
        return client
    }

    func testSwiftClientAgainstIsolatedLocalAPI() async throws {
        let alex = APIClient(baseURL: IsolatedSmoke.baseURL)
        let sam = APIClient(baseURL: IsolatedSmoke.baseURL)

        let health: HealthStatus = try await alex.send("GET", "/health")
        XCTAssertTrue(health.ok)
        XCTAssertEqual(health.database, "embedded")

        do {
            let _: DevLoginResponse = try await alex.send(
                "POST",
                "/dev/login",
                body: DevLoginRequest(persona: "alex", adult: false)
            )
            XCTFail("Age gate should reject adult:false")
        } catch let error as APIError {
            XCTAssertEqual(error.status, 403)
            XCTAssertEqual(error.code, "age_required")
        }

        let alexLogin: DevLoginResponse = try await alex.send(
            "POST",
            "/dev/login",
            body: DevLoginRequest(persona: "alex", adult: true)
        )
        XCTAssertNil(alexLogin.me.profile)
        XCTAssertNotNil(WireDate.parse(alexLogin.expiresAt))
        alex.setToken(alexLogin.token)

        var alexProfile = Profile.defaults
        alexProfile.handle = "alex"
        XCTAssertEqual(alexProfile.origin, "anywhere")
        let alexMe: Me = try await alex.send("PUT", "/me", body: alexProfile)
        XCTAssertEqual(alexMe.profile?.handle, "alex")
        XCTAssertEqual(alexMe.profile?.origin, "anywhere")

        let today: TodayFeed = try await PersonalAPI.today(alex)
        let catalog: QuestCatalog = try await PersonalAPI.quests(alex)
        XCTAssertFalse(today.quests.isEmpty)
        XCTAssertTrue(today.quests.contains(where: { $0.costCents == 0 }))
        XCTAssertNil(today.active)
        XCTAssertEqual(today.totalXP, 0)
        XCTAssertFalse(catalog.quests.isEmpty)
        XCTAssertTrue(catalog.quests.contains(where: { $0.costCents == 0 }))
        XCTAssertTrue(catalog.quests.allSatisfy(\.isPortable))

        let portableID = "11000000-0000-4000-8000-000000000001"
        let chosen = try XCTUnwrap(
            catalog.quests.first(where: { $0.id == portableID })
                ?? today.quests.first(where: { $0.id == portableID })
                ?? catalog.quests.first(where: { $0.minutes <= 15 && $0.costCents == 0 && $0.isPortable })
        )
        let detail: Quest = try await PersonalAPI.quest(alex, id: chosen.id)
        XCTAssertEqual(detail.id, chosen.id)
        XCTAssertTrue(detail.isPortable)
        XCTAssertNil(detail.lat)
        XCTAssertNil(detail.lng)
        XCTAssertNil(detail.distanceM)

        let key = "22222222-2222-4222-8222-222222222222"
        let session = try await PersonalAPI.accept(alex, questId: detail.id, key: key)
        let replay = try await PersonalAPI.accept(alex, questId: detail.id, key: key)
        XCTAssertEqual(session.id, replay.id)

        let todayActive: TodayFeed = try await PersonalAPI.today(alex)
        XCTAssertEqual(todayActive.active?.id, session.id)

        let first = try await PersonalAPI.complete(alex, sessionId: session.id)
        let second = try await PersonalAPI.complete(alex, sessionId: session.id)
        XCTAssertEqual(first.memory.id, second.memory.id)
        XCTAssertEqual(first.memory.method, "self")
        XCTAssertGreaterThan(first.totalXP, 0)
        XCTAssertEqual(second.totalXP, first.totalXP)

        let journal: MemoryJournal = try await PersonalAPI.memories(alex)
        XCTAssertEqual(journal.memories.map(\.id), [first.memory.id])

        let recap: RecapSummary = try await PersonalAPI.recap(alex)
        XCTAssertEqual(recap.count, 1)
        XCTAssertEqual(recap.xp, first.totalXP)

        let samLogin: DevLoginResponse = try await sam.send(
            "POST",
            "/dev/login",
            body: DevLoginRequest(persona: "sam", adult: true)
        )
        XCTAssertNil(samLogin.me.profile)
        sam.setToken(samLogin.token)
        var samProfile = Profile.defaults
        samProfile.handle = "sam"
        let samMe: Me = try await sam.send("PUT", "/me", body: samProfile)
        let samMemories: MemoryJournal = try await PersonalAPI.memories(sam)
        XCTAssertTrue(samMemories.memories.isEmpty)
        XCTAssertNotEqual(samMe.id, alexMe.id)

        let crew = try await CrewAPI.create(api: alex, name: "Smoke crew")
        XCTAssertEqual(crew.ownerId, alexMe.id)
        let invite = try await CrewAPI.createInvite(api: alex, crewId: crew.id)
        XCTAssertFalse(invite.token.isEmpty)
        let joined = try await CrewAPI.redeem(api: sam, token: invite.token)
        XCTAssertEqual(joined.id, crew.id)
        XCTAssertEqual(joined.members.count, 2)

        let start = CrewDate.nextQuarterUTC(from: Date().addingTimeInterval(20 * 60))
        let end = start.addingTimeInterval(3 * 60 * 60)
        let interval = TimeIntervalDTO(start: WireDate.format(start), end: WireDate.format(end))
        let alexGrant = try await CrewAPI.putAvailability(api: alex, crewId: crew.id, intervals: [interval])
        let samGrant = try await CrewAPI.putAvailability(api: sam, crewId: crew.id, intervals: [interval])
        XCTAssertEqual(alexGrant.intervals.count, 1)
        XCTAssertEqual(samGrant.intervals.count, 1)

        let suggestions = try await CrewAPI.suggestions(api: alex, crewId: crew.id, minutes: 60)
        XCTAssertGreaterThanOrEqual(suggestions.memberCount, 2)
        XCTAssertGreaterThanOrEqual(suggestions.respondedCount, 2)

        let planStart = try XCTUnwrap(suggestions.slots.first?.start)
        let plan = try await CrewAPI.createPlan(
            api: alex,
            crewId: crew.id,
            start: planStart,
            minutes: 60,
            options: ["Campus lawn sit", "Downtown mural walk"]
        )
        XCTAssertEqual(plan.state, "poll")
        XCTAssertNil(plan.myVoteId)
        XCTAssertNil(plan.myRsvp)

        let voted = try await CrewAPI.vote(api: sam, planId: plan.id, optionId: plan.options[0].id)
        XCTAssertEqual(voted.myVoteId, plan.options[0].id)
        XCTAssertNil(voted.myRsvp)

        let confirmed = try await CrewAPI.confirm(
            api: alex,
            planId: plan.id,
            optionId: plan.options[0].id,
            expectedFreeCount: voted.freeCount
        )
        XCTAssertEqual(confirmed.state, "confirmed")
        XCTAssertEqual(confirmed.selectedOptionId, plan.options[0].id)

        let rsvp = try await CrewAPI.rsvp(api: sam, planId: plan.id, status: "going")
        XCTAssertEqual(rsvp.myRsvp, "going")
        XCTAssertEqual(rsvp.myVoteId, plan.options[0].id)

        let _: OK = try await CrewAPI.revokeAvailability(api: sam, crewId: crew.id)
        let revoked: Grant = try await CrewAPI.availability(api: sam, crewId: crew.id)
        XCTAssertTrue(revoked.intervals.isEmpty)

        let _: OK = try await CrewAPI.report(api: alex, userId: samMe.id, reason: "Integration smoke report")
        let _: OK = try await CrewAPI.block(api: alex, userId: samMe.id)
        do {
            let _: Crew = try await CrewAPI.get(api: sam, id: crew.id)
            XCTFail("Blocked member should lose crew access")
        } catch let error as APIError {
            XCTAssertTrue(error.status == 403 || error.status == 404)
        }

        let _: OK = try await alex.send("DELETE", "/account")
        do {
            let _: Me = try await alex.send("GET", "/me")
            XCTFail("Deleted account token should be invalid")
        } catch let error as APIError {
            XCTAssertEqual(error.status, 401)
        }

        let _: OK = try await sam.send("DELETE", "/account")
    }
}
