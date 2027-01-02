import XCTest
@testable import Detour

@MainActor
final class ClearingTests: XCTestCase {
    private let me = ClearingStage.Resident(id: "me", name: "Blip")

    private func people(_ count: Int) -> [ClearingStage.Resident] {
        (0..<count).map { ClearingStage.Resident(id: "p\($0)", name: "friend\($0)") }
    }

    private func ships(_ count: Int, members: [String] = []) -> [ClearingStage.Ship] {
        (0..<count).map { ClearingStage.Ship(id: "c\($0)", name: "Crew \($0)", members: members) }
    }

    private func stage(friends: Int, crews: Int = 1, members: [String] = ["me", "p0", "p1"], calm: Bool = false) -> ClearingStage {
        let stage = ClearingStage()
        stage.calm = calm
        stage.update(me: me, friends: people(friends), ships: ships(crews, members: members))
        return stage
    }

    private func present(_ stage: ClearingStage) -> [String] {
        stage.actors.filter { $0.mode != .leave }.map(\.id)
    }

    private func assertInsideWalk(_ stage: ClearingStage, file: StaticString = #filePath, line: UInt = #line) {
        for actor in stage.actors where actor.mode == .idle || actor.mode == .chase {
            XCTAssertTrue(ClearingStage.walk.x.contains(actor.x), "\(actor.id) x \(actor.x)", file: file, line: line)
            XCTAssertTrue(ClearingStage.walk.y.contains(actor.y), "\(actor.id) y \(actor.y)", file: file, line: line)
        }
    }

    func testAtMostEightWithYouAndTheFirstFriends() {
        let stage = stage(friends: 20)
        XCTAssertEqual(present(stage), ["me"] + (0..<7).map { "p\($0)" })
    }

    func testAloneIsJustYouWithTheCenteredPad() {
        let stage = stage(friends: 0, crews: 0)
        XCTAssertEqual(present(stage), ["me"])
        XCTAssertEqual(stage.padSpot, ClearingStage.lonePadSpot)
        stage.update(me: me, friends: people(1), ships: [])
        XCTAssertEqual(stage.padSpot, ClearingStage.padSpot)
    }

    func testUpdateKeepsEveryoneWhereTheyWere() {
        let stage = stage(friends: 5)
        stage.advance(by: 3)
        let before = stage.actors.map { [$0.x, $0.y] }
        var friends = people(5)
        friends[0].name = "renamed"
        stage.update(me: me, friends: friends.reversed(), ships: ships(1))
        XCTAssertEqual(stage.actors.map { [$0.x, $0.y] }, before)
        XCTAssertEqual(stage.actor("p0")?.name, "renamed")
        stage.update(me: me, friends: Array(friends.dropFirst()), ships: ships(1))
        XCTAssertNil(stage.actor("p0"))
        XCTAssertNotNil(stage.actor("me"))
    }

    func testSomeoneRemovedWalksOff() {
        let stage = stage(friends: 2)
        stage.update(me: me, friends: Array(people(2).dropFirst()), ships: ships(1))
        XCTAssertNil(stage.actor("p0"))
        XCTAssertEqual(stage.actors.count, 3)
        stage.advance(by: 5)
        XCTAssertEqual(stage.actors.count, 2)
    }

    func testBoardingFinishesWithinTheLimitAndReportsOnce() {
        let stage = stage(friends: 3)
        var entered: [String] = []
        stage.onEntered = { entered.append($0) }
        stage.board("c0")
        XCTAssertEqual(stage.phase, .boarding)
        stage.advance(by: 1.35)
        XCTAssertEqual(stage.phase, .inside)
        XCTAssertEqual(stage.iris, 1)
        XCTAssertEqual(entered, ["c0"])
        stage.advance(by: 2)
        XCTAssertEqual(entered, ["c0"])
    }

    func testSecondTapSkipsAhead() {
        let stage = stage(friends: 3)
        var entered = 0
        stage.onEntered = { _ in entered += 1 }
        stage.board("c0")
        stage.board("c0")
        XCTAssertEqual(stage.phase, .inside)
        stage.board("c0")
        XCTAssertEqual(entered, 1)
    }

    func testCrewHopsBackOut() {
        let stage = stage(friends: 3)
        stage.board("c0")
        stage.advance(by: 2)
        stage.comeOut()
        XCTAssertEqual(stage.iris, 0)
        XCTAssertTrue(stage.actors.allSatisfy { $0.visible == 1 })
        stage.advance(by: 8)
        XCTAssertEqual(stage.phase, .out)
        XCTAssertNil(stage.boardingID)
        assertInsideWalk(stage)
    }

    func testCancelNeverLeavesTheIrisUp() {
        let stage = stage(friends: 3)
        stage.board("c0")
        stage.advance(by: 0.9)
        stage.cancelBoarding()
        XCTAssertEqual(stage.phase, .out)
        XCTAssertEqual(stage.iris, 0)
    }

    func testLosingTheCrewMidBoardingCallsItOff() {
        let stage = stage(friends: 3)
        stage.board("c0")
        stage.update(me: me, friends: people(3), ships: [])
        XCTAssertEqual(stage.phase, .out)
        XCTAssertTrue(stage.actors.allSatisfy { $0.visible == 1 })
    }

    func testSummoningIntoAFullClearingSwapsSomeoneOut() {
        let stage = stage(friends: 12)
        stage.summon(people(12)[10])
        XCTAssertEqual(present(stage).count, ClearingStage.maxAliens)
        XCTAssertTrue(present(stage).contains("p10"))
        XCTAssertTrue(present(stage).contains("me"))
        stage.advance(by: 8)
        XCTAssertEqual(stage.actors.count, ClearingStage.maxAliens)
        // A refresh doesn't send the newcomer home again.
        stage.update(me: me, friends: people(12), ships: ships(1))
        XCTAssertNotNil(stage.actor("p10"))
        XCTAssertEqual(present(stage).count, ClearingStage.maxAliens)
    }

    func testNobodyWandersOffTheClearing() {
        let stage = stage(friends: 7)
        for _ in 0..<600 {
            stage.advance(by: 0.5)
            assertInsideWalk(stage)
            XCTAssertTrue((30...360).contains(stage.ball.x))
            XCTAssertTrue((475...710).contains(stage.ball.y))
        }
    }

    func testHugeTimeStepsAreSafe() {
        let stage = stage(friends: 7)
        stage.advance(by: 10_000)
        stage.advance(to: Date())
        stage.advance(to: Date().addingTimeInterval(86_400))
        stage.advance(by: -1)
        XCTAssertLessThan(stage.time, 10)
        assertInsideWalk(stage)
    }

    func testCarryingStaysOnTheClearingAndATapPokes() {
        let stage = stage(friends: 1)
        let friend = stage.actor("p0")!
        let point = CGPoint(x: friend.x, y: friend.y - 20)
        XCTAssertTrue(stage.touchBegan(at: point))
        XCTAssertTrue(stage.touchMoved(to: CGPoint(x: -500, y: 5_000)))
        XCTAssertEqual(stage.touchEnded(), .carried)
        XCTAssertTrue(ClearingStage.walk.x.contains(friend.x))
        XCTAssertTrue(ClearingStage.walk.y.contains(friend.y))
        XCTAssertTrue(stage.touchBegan(at: CGPoint(x: friend.x, y: friend.y - 20)))
        XCTAssertEqual(stage.touchEnded(), .friend("p0"))
        XCTAssertTrue(friend.look.lines.contains(friend.say))
    }

    func testReduceMotionIsStillAndInstant() {
        let stage = stage(friends: 5, calm: true)
        let before = stage.actors.map { [$0.x, $0.y] }
        stage.advance(by: 20)
        XCTAssertEqual(stage.actors.map { [$0.x, $0.y] }, before)
        XCTAssertTrue(stage.actors.allSatisfy { $0.nap == 0 && $0.z == 0 })
        var entered = 0
        stage.onEntered = { _ in entered += 1 }
        stage.board("c0")
        XCTAssertEqual(stage.phase, .inside)
        XCTAssertEqual(entered, 1)
        stage.comeOut()
        XCTAssertEqual(stage.phase, .out)
        assertInsideWalk(stage)
    }

    func testShipLookComesFromTheCrewIdOnly() {
        let one = ClearingStage.Ship(id: "crew-42", name: "A")
        let two = ClearingStage.Ship(id: "crew-42", name: "B", lights: true, flag: true)
        XCTAssertEqual(one.shape, two.shape)
        XCTAssertEqual(one.tint, two.tint)
        let shapes = Set((0..<30).map { ClearingStage.Ship(id: "crew-\($0)", name: "").shape })
        XCTAssertEqual(shapes, [0, 1, 2])
    }

    func testShipsPageInThrees() {
        XCTAssertEqual(stage(friends: 1, crews: 0).pageCount, 1)
        XCTAssertEqual(stage(friends: 1, crews: 3).pageCount, 1)
        XCTAssertEqual(stage(friends: 1, crews: 4).pageCount, 2)
        let stage = stage(friends: 1, crews: 8)
        XCTAssertEqual(stage.pageCount, 3)
        stage.show(page: 9)
        XCTAssertEqual(stage.page, 2)
        stage.show(page: 0)
        stage.dragPages(by: -200)
        stage.endPageDrag(throwDistance: -300)
        XCTAssertEqual(stage.page, 1)
        stage.advance(by: 2)
        XCTAssertEqual(stage.pageOffset, 1, accuracy: 0.01)
        stage.update(me: me, friends: people(1), ships: ships(2))
        XCTAssertEqual(stage.page, 0)
    }

    func testTheGroundSitsAboveTheTabBarOnEveryPhone() {
        for (size, top, tabTop) in [(CGSize(width: 375, height: 667), 20.0, 605.0), (CGSize(width: 402, height: 874), 62.0, 780.0),
                                    (CGSize(width: 440, height: 956), 62.0, 862.0)] {
            let layout = ClearingLayout(size: size, safeTop: top, tabTop: tabTop)
            // Names under the lowest aliens stay clear of the tab bar, and ships clear of the title.
            XCTAssertLessThan(layout.view(CGPoint(x: 0, y: ClearingStage.walk.y.upperBound + 23)).y, tabTop)
            XCTAssertGreaterThan(layout.view(CGPoint(x: 0, y: 282)).y, top + 50)
        }
    }
}
