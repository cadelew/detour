import AVFoundation
import XCTest
@testable import Detour

final class DenTests: XCTestCase {
    private func lore(_ id: String, by user: String, canon: Bool = false, voted: Bool = false, votes: Int = 0) -> Lore {
        Lore(id: id, userId: user, handle: user, title: "Quest", category: "food", caption: "Hi", createdAt: "",
             canon: canon, votes: votes, votesNeeded: 2, voted: voted, canRemove: false)
    }

    private func den(energy: Int, kitchen: Bool = false, lore: [Lore] = []) -> Den {
        Den(crewId: "c", name: "Porch Goblins", energy: energy, goal: 100, kitchen: kitchen, lore: lore)
    }

    func testDecodesServerShape() throws {
        let json = Data("""
        {"crewId":"c","name":"Porch Goblins","energy":20,"goal":100,"kitchen":false,"lore":[
          {"id":"l","userId":"u","handle":"alex","title":"Q","category":"food","caption":"Hi",
           "createdAt":"2027-01-15T18:00:00.000Z","canon":false,"votes":0,"votesNeeded":1,"voted":false,"canRemove":true}]}
        """.utf8)
        let decoded = try JSONDecoder().decode(Den.self, from: json)
        XCTAssertEqual(decoded.energy, 20)
        XCTAssertTrue(decoded.lore[0].canRemove)
    }

    func testPhotoTravelsAsBase64() throws {
        let body = try JSONEncoder().encode(ShareLoreBody(memoryId: "m", caption: "c", photo: Data([0xFF, 0xD8])))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(object["photo"], "/9g=")
        XCTAssertEqual(try JSONDecoder().decode(LorePhoto.self, from: Data(#"{"jpeg":"/9g="}"#.utf8)).jpeg, Data([0xFF, 0xD8]))
    }

    func testCaptionRules() {
        XCTAssertNil(DenLogic.validatedCaption("  \n "))
        XCTAssertEqual(DenLogic.validatedCaption("  Greg owes us  "), "Greg owes us")
        XCTAssertNotNil(DenLogic.validatedCaption(String(repeating: "x", count: 70)))
        XCTAssertNil(DenLogic.validatedCaption(String(repeating: "x", count: 71)))
        XCTAssertNil(DenLogic.validatedCaption(String(repeating: "👩‍👩‍👧‍👦", count: 15)), "Server counts code points")
    }

    func testOnlyOtherPeoplesUnvotedLoreNeedsAVote() {
        let full = den(energy: 0, lore: [
            lore("mine", by: "me"), lore("voted", by: "sam", voted: true),
            lore("canon", by: "sam", canon: true), lore("todo", by: "jo"),
        ])
        XCTAssertEqual(DenLogic.needsVote(full, userId: "me").map(\.id), ["todo"])
    }

    func testSpotsWhenTheServerKeptAnEarlierShare() {
        let full = den(energy: 0, lore: [lore("a", by: "me")])
        XCTAssertTrue(DenLogic.contains(full, caption: "Hi", userId: "me"))
        XCTAssertFalse(DenLogic.contains(full, caption: "New words", userId: "me"))
        XCTAssertFalse(DenLogic.contains(full, caption: "Hi", userId: "sam"))
    }

    func testProgressAndCopy() {
        XCTAssertEqual(DenLogic.progress(den(energy: 70)), 0.7)
        XCTAssertEqual(DenLogic.progress(den(energy: 240, kitchen: true)), 1)
        XCTAssertEqual(DenLogic.goalLine(den(energy: 70)), "30 more energy opens the kitchen")
        XCTAssertEqual(DenLogic.voteLine(lore("a", by: "me", votes: 1), userId: "me"), "Your crew decides. 1 more vote makes it canon.")
    }

    func testKitchenPartyHappensOncePerPerson() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "DenTests"))
        defaults.removePersistentDomain(forName: "DenTests")
        let store = KitchenPartyStore(defaults: defaults)
        let open = den(energy: 100, kitchen: true)
        XCTAssertFalse(store.shouldCelebrate(den(energy: 90), userId: "a"))
        XCTAssertTrue(store.shouldCelebrate(open, userId: "a"))
        store.markSeen(open, userId: "a")
        XCTAssertFalse(store.shouldCelebrate(open, userId: "a"))
        XCTAssertTrue(store.shouldCelebrate(open, userId: "b"))
    }

    func testUploadIsSmallAndCarriesNoLocation() throws {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000), format: format).jpegData(withCompressionQuality: 1) {
            UIColor.orange.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 3000, height: 2000))
        }
        let upload = try DenLogic.uploadJPEG(from: big)
        XCTAssertLessThanOrEqual(upload.count, DenLogic.maxPhotoBytes)
        XCTAssertEqual(UIImage(data: upload)?.size.width, 1080)
        XCTAssertFalse(JournalPhotoMetadata.hasGPSOrSensitiveEXIF(upload))
    }

    // MARK: The room

    private func member(_ id: String) -> Member { Member(id: id, handle: id) }

    private func roomStore() throws -> DenRoomStore {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "DenRoomTests"))
        defaults.removePersistentDomain(forName: "DenRoomTests")
        return DenRoomStore(defaults: defaults, userId: "me", crewId: "c")
    }

    @MainActor
    private func run(_ stage: DenStage, _ seconds: Double) {
        for _ in 0..<Int(seconds * 90) { stage.step(1 / 90) }
    }

    func testLayoutSortsLoreIntoHandVotesAndWall() {
        let full = den(energy: 0, lore: [
            lore("new", by: "me"), lore("up", by: "me"), lore("vote", by: "sam"), lore("later", by: "sam"),
            lore("stranger", by: "gone"), lore("canon", by: "jo", canon: true),
        ])
        let layout = DenLayout(den: full, members: ["me", "sam", "jo"], userId: "me", hung: ["up"])
        XCTAssertEqual(layout.hand, ["new"])
        XCTAssertEqual(layout.held, ["vote": "sam", "stranger": "jo"], "Sam has one pair of hands, and Jo covers for a missing member")
        XCTAssertEqual(layout.wall, ["up", "later", "canon"])
    }

    @MainActor
    func testHangingAPhotoDeliversItsEnergyOnce() throws {
        let store = try roomStore(), stage = DenStage(), full = den(energy: 20, lore: [lore("a", by: "me")])
        stage.update(den: full, members: [member("me")], userId: "me", celebrate: false, store: store)
        run(stage, 1)
        XCTAssertEqual(store.energy, 0, "Energy waits for the slap")
        let photo = try XCTUnwrap(stage.photos.first)
        XCTAssertEqual(photo.place, .hand)
        stage.touchBegan(at: photo.at)
        stage.touchMoved(to: CGPoint(x: 180, y: 500))
        run(stage, 0.2)
        stage.touchEnded(at: CGPoint(x: 180, y: 300), velocity: CGPoint(x: 0, y: -1500))
        run(stage, 4)
        XCTAssertEqual(photo.place, .wall)
        XCTAssertEqual(store.energy, 20)
        XCTAssertEqual(store.hung, ["a"])
        XCTAssertEqual(stage.things.map(\.kind), [.croissant])
        stage.update(den: full, members: [member("me")], userId: "me", celebrate: false, store: store)
        run(stage, 3)
        XCTAssertEqual(store.energy, 20)
        XCTAssertEqual(stage.photos.count, 1)
    }

    @MainActor
    func testDroppedPhotoGoesBackToYourHand() throws {
        let store = try roomStore(), stage = DenStage()
        stage.update(den: den(energy: 20, lore: [lore("a", by: "me")]), members: [member("me")], userId: "me", celebrate: false, store: store)
        run(stage, 1)
        let photo = try XCTUnwrap(stage.photos.first)
        stage.touchBegan(at: photo.at)
        stage.touchMoved(to: CGPoint(x: 195, y: 690))
        stage.touchEnded(at: CGPoint(x: 195, y: 690), velocity: .zero)
        XCTAssertEqual(photo.place, .hand)
        XCTAssertTrue(store.hung.isEmpty)
    }

    @MainActor
    func testVotedPhotoMovesFromGoblinToWall() throws {
        let store = try roomStore(), stage = DenStage(), crew = [member("me"), member("sam")]
        stage.update(den: den(energy: 20, lore: [lore("a", by: "sam")]), members: crew, userId: "me", celebrate: false, store: store)
        run(stage, 0.5)
        XCTAssertEqual(stage.photos.first?.place, .held("sam"))
        var opened: String?
        stage.onOpen = { opened = $0.id }
        stage.activate(stage.photos[0])
        XCTAssertEqual(opened, "a")
        stage.update(den: den(energy: 30, lore: [lore("a", by: "sam", canon: true, voted: true, votes: 1)]), members: crew, userId: "me", celebrate: false, store: store)
        run(stage, 4)
        XCTAssertEqual(stage.photos.first?.place, .wall)
        XCTAssertEqual(store.energy, 30)
    }

    @MainActor
    func testKitchenOpensAfterTheEnergyLands() throws {
        let store = try roomStore(), stage = DenStage()
        var parties = 0
        stage.onKitchenParty = { parties += 1 }
        stage.update(den: den(energy: 100, kitchen: true, lore: [lore("a", by: "me")]), members: [member("me")], userId: "me", celebrate: true, store: store)
        run(stage, 1)
        XCTAssertFalse(stage.kitchenOpen)
        stage.activate(stage.photos[0])
        run(stage, 5)
        XCTAssertTrue(stage.kitchenOpen)
        XCTAssertEqual(parties, 1)
    }

    func testSynthesizedClipIsAPlayableWAV() throws {
        let player = try AVAudioPlayer(data: DenClip(170, 45, 0.2, 0.9, noise: 0.7).wav())
        XCTAssertEqual(player.duration, 0.2, accuracy: 0.01)
    }

    @MainActor
    func testThrownGoblinsStayInTheRoom() throws {
        let store = try roomStore(), stage = DenStage()
        let crew = ["me", "sam", "jo", "alex", "kim", "lee"].map(member)
        stage.update(den: den(energy: 0), members: crew, userId: "me", celebrate: false, store: store)
        XCTAssertEqual(stage.actors.count, 5)
        for actor in stage.actors {
            stage.touchBegan(at: CGPoint(x: actor.x, y: actor.y - 30))
            stage.touchMoved(to: CGPoint(x: 200, y: 300))
            run(stage, 0.1)
            stage.touchEnded(at: CGPoint(x: 200, y: 300), velocity: CGPoint(x: 4000, y: -4000))
            run(stage, 1)
        }
        run(stage, 5)
        for actor in stage.actors {
            XCTAssertTrue((20...370).contains(actor.x), "\(actor.x)")
            XCTAssertLessThanOrEqual(actor.y, actor.floor)
        }
    }
}
