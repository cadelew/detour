import SwiftUI

/// Who is in the clearing and what they are doing. Runs in small fixed steps on a 390×844 stage.
@MainActor
final class ClearingStage {
    nonisolated static let size = CGSize(width: 390, height: 844)
    /// Where aliens can stand. Only the ones boarding, climbing out or walking off leave it.
    static let walk = (x: CGFloat(42)...CGFloat(348), y: CGFloat(472)...CGFloat(708))
    /// Yours included.
    static let maxAliens = 8
    static let shipsPerPage = 3
    static let shipSpots = [CGPoint(x: 76, y: 404), CGPoint(x: 200, y: 366), CGPoint(x: 318, y: 408)]
    static let padSpot = CGPoint(x: 322, y: 664)
    static let lonePadSpot = CGPoint(x: 195, y: 440)
    /// The longest a crew takes to get aboard, then the iris. About 1.3 seconds together.
    static let boardLimit = 0.8
    static let irisTime = 0.45

    private static let tick = 1.0 / 60
    private static let starts = [CGPoint(x: 195, y: 600), CGPoint(x: 88, y: 520), CGPoint(x: 150, y: 490), CGPoint(x: 250, y: 510),
                                 CGPoint(x: 318, y: 535), CGPoint(x: 62, y: 640), CGPoint(x: 130, y: 690), CGPoint(x: 228, y: 690)]

    struct Resident: Equatable {
        var id: String
        var name: String
        var companion: Companion? = nil

        /// Someone whose alien hasn't reached their account gets a stand-in that never changes.
        var look: AlienLook { companion?.look ?? ClearingStage.standIn(for: id).look }
    }

    struct Ship: Equatable {
        var id: String
        var name: String
        /// A poll is waiting, so its lights blink.
        var lights = false
        /// A confirmed plan is coming up, so it flies a flag.
        var flag = false
        var members: [String] = []

        var shape: Int { Int(ClearingStage.hash(id) % 3) }
        var tint: Int { Int(ClearingStage.hash(id) / 3 % 5) }
    }

    enum Mode { case idle, chase, board, come, leave }
    enum Phase: Equatable { case out, boarding, entering, inside, returning }

    final class Actor {
        let id: String
        var name: String
        var look: AlienLook
        var companion: Companion?
        var x: CGFloat, y: CGFloat, z: CGFloat = 0, vz: CGFloat = 0
        var target: CGPoint
        var mode = Mode.idle
        var wait = Double.random(in: 0...2)
        var nap = 0.0, happy = 0.0, sayLeft = 0.0
        var say = ""
        var squash: CGFloat = 0, walk: CGFloat = 0, face: CGFloat = 0, visible: CGFloat = 1
        var rush: CGFloat = 330
        var moving = false, chasingBall = false, gone = false
        weak var greeting: Actor?

        var arrived: Bool { hypot(target.x - x, target.y - y) <= 4 }
        var scale: CGFloat { ClearingStage.depth(y) }

        init(_ resident: Resident, at point: CGPoint) {
            (id, name, companion, look) = (resident.id, resident.name, resident.companion, resident.look)
            (x, y, target) = (point.x, point.y, point)
        }
    }

    struct Ball { var x: CGFloat = 150, y: CGFloat = 610, z: CGFloat = 0, vx: CGFloat = 0, vy: CGFloat = 0, vz: CGFloat = 0, spin: CGFloat = 0 }

    enum Touch: Equatable { case none, ground, me, friend(String), carried }

    private(set) var actors: [Actor] = []
    private(set) var ships: [Ship] = []
    private(set) var ball = Ball()
    private(set) var phase = Phase.out
    private(set) var phaseTime = 0.0
    private(set) var iris: CGFloat = 0
    private(set) var boardingID: String?
    private(set) var time = 0.0
    private(set) var page = 0
    /// The page on screen, part way while sliding.
    private(set) var pageOffset: CGFloat = 0
    private(set) var meID = ""
    private(set) var alone = false
    private var pageDragFrom: CGFloat?
    private var last: Date?
    private var drag: (actor: Actor, start: CGPoint, offset: CGPoint, moved: Bool)?

    var calm = false
    /// The iris has started to close over the screen.
    var onIris: () -> Void = {}
    var onEntered: (String) -> Void = { _ in }

    var padSpot: CGPoint { alone ? Self.lonePadSpot : Self.padSpot }
    var pageCount: Int { max(1, (ships.count + Self.shipsPerPage - 1) / Self.shipsPerPage) }

    nonisolated static func hash(_ id: String) -> UInt32 {
        id.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 }
    }

    /// The drawer shows the same one.
    nonisolated static func standIn(for id: String) -> Alien { .forMember(at: Int(hash(id) % 3)) }

    nonisolated static func depth(_ y: CGFloat) -> CGFloat { 0.4 + (max(y, 440) - 460) / 240 * 0.19 }

    static func inside(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, walk.x.lowerBound), walk.x.upperBound), y: min(max(point.y, walk.y.lowerBound), walk.y.upperBound))
    }

    func actor(_ id: String) -> Actor? { actors.first { $0.id == id && $0.mode != .leave } }

    // MARK: Data in

    /// New data never moves anyone who is already here. `friends` come most shared crews first.
    func update(me: Resident, friends: [Resident], ships: [Ship]) {
        let first = actors.isEmpty
        meID = me.id
        self.ships = ships
        alone = friends.isEmpty && ships.isEmpty
        page = min(page, pageCount - 1)
        if let boardingID, !ships.contains(where: { $0.id == boardingID }) { cancelBoarding() }

        var byID: [String: Resident] = [:]
        for friend in friends where friend.id != me.id { byID[friend.id] = friend }
        byID[me.id] = me
        for actor in actors where byID[actor.id] == nil && actor.mode != .leave { sendOff(actor) }
        for actor in actors {
            guard let resident = byID[actor.id] else { continue }
            actor.name = resident.name
            if actor.companion != resident.companion { (actor.companion, actor.look) = (resident.companion, resident.look) }
        }
        var staying = Set(actors.filter { $0.mode != .leave }.map(\.id))
        var count = staying.count
        for resident in [me] + friends where !staying.contains(resident.id) && count < Self.maxAliens {
            let actor = Actor(resident, at: first ? Self.starts[count] : spot())
            if first, count == 5, !calm { actor.nap = 14 }
            actors.removeAll { $0.id == resident.id }
            actors.append(actor)
            staying.insert(resident.id)
            count += 1
        }
    }

    /// Brings someone from your list into view. If the clearing is full, somebody else heads off.
    func summon(_ resident: Resident) {
        if actor(resident.id) == nil {
            actors.removeAll { $0.id == resident.id }
            let present = actors.filter { $0.mode != .leave }
            if present.count >= Self.maxAliens, let leaver = present.last(where: { $0.id != meID && $0.mode != .board }) {
                sendOff(leaver)
            }
            let newcomer = Actor(resident, at: CGPoint(x: 435, y: 560))
            newcomer.mode = .come
            newcomer.target = CGPoint(x: .random(in: 200...290), y: .random(in: 500...590))
            actors.append(newcomer)
        }
        present(resident.id)
    }

    /// Off the left edge, and gone once there.
    private func sendOff(_ actor: Actor) {
        actor.mode = .leave
        actor.nap = 0
        actor.chasingBall = false
        actor.greeting = nil
        actor.target = CGPoint(x: -50, y: actor.y)
    }

    /// Walks someone up out of the way of their card.
    func present(_ id: String) {
        guard let actor = actor(id), actor.mode != .board else { return }
        actor.nap = 0
        if actor.y > 520 || actor.mode == .come {
            actor.chasingBall = false
            actor.greeting = nil
            actor.mode = .come
            actor.target = CGPoint(x: min(max(actor.x, 70), 320), y: 505)
            actor.wait = 5
        } else if actor.mode == .idle, !calm {
            actor.vz = 250
        }
        if calm { settle(actor) }
    }

    // MARK: Ships

    /// Sends a crew to its ship. Tapping again while they run skips to the end.
    func board(_ shipID: String) {
        switch phase {
        case .boarding, .entering:
            enter()
            return
        case .inside: return
        case .out, .returning: break
        }
        guard let index = ships.firstIndex(where: { $0.id == shipID }) else { return }
        show(page: index / Self.shipsPerPage)
        let ship = ships[index], spot = Self.shipSpots[index % Self.shipsPerPage]
        boardingID = shipID
        phase = .boarding
        phaseTime = 0
        iris = 0
        drag = nil
        for actor in actors where actor.mode != .leave && (actor.id == meID || ship.members.contains(actor.id)) {
            actor.target = CGPoint(x: spot.x, y: spot.y + 6)
            actor.mode = .board
            actor.rush = max(330, hypot(actor.target.x - actor.x, actor.target.y - actor.y) / 0.65)
            actor.nap = 0
            actor.chasingBall = false
            actor.greeting = nil
        }
        if calm { enter() }
    }

    private func enter() {
        guard let id = boardingID, phase != .inside else { return }
        for actor in actors where actor.mode == .board { actor.visible = 0 }
        phase = .inside
        iris = 1
        onIris()
        onEntered(id)
    }

    /// Back from the den: the iris is gone and the crew hops out again.
    func comeOut() {
        guard phase != .out, phase != .returning else { return }
        let index = ships.firstIndex { $0.id == boardingID }
        for actor in actors where actor.mode == .board {
            if let index {
                let spot = Self.shipSpots[index % Self.shipsPerPage]
                (actor.x, actor.y) = (spot.x, spot.y + 8)
            }
            actor.visible = 1
            actor.mode = .come
            actor.target = self.spot()
            if !calm { actor.vz = .random(in: 150...230) }
            if calm { settle(actor) }
        }
        iris = 0
        phaseTime = 0
        phase = calm || index == nil ? .out : .returning
        if phase == .out { boardingID = nil }
    }

    /// Walking away mid-boarding calls it off.
    func cancelBoarding() {
        guard phase != .out else { return }
        comeOut()
        phase = .out
        boardingID = nil
    }

    /// How far open a ship's hatch is.
    func hatch(_ shipID: String) -> CGFloat {
        guard shipID == boardingID else { return 0 }
        switch phase {
        case .out: return 0
        case .boarding: return min(1, CGFloat(phaseTime) * 4)
        case .entering, .inside, .returning: return 1
        }
    }

    // MARK: Paging

    func show(page new: Int, sliding: Bool = true) {
        page = min(max(new, 0), pageCount - 1)
        pageDragFrom = nil
        if calm || !sliding { pageOffset = CGFloat(page) }
    }

    /// `distance` is how far the finger has moved sideways, in stage points.
    func dragPages(by distance: CGFloat) {
        guard phase == .out || phase == .returning, pageCount > 1 else { return }
        let from = pageDragFrom ?? pageOffset
        pageDragFrom = from
        var offset = from - distance / Self.size.width
        let end = CGFloat(pageCount - 1)
        if offset < 0 { offset /= 3 } else if offset > end { offset = end + (offset - end) / 3 }
        pageOffset = offset
    }

    /// `throwDistance` is where the finger was heading.
    func endPageDrag(throwDistance: CGFloat) {
        guard pageDragFrom != nil else { return }
        let step = throwDistance < -80 ? 1 : throwDistance > 80 ? -1 : 0
        show(page: page + step)
    }

    // MARK: Touch

    private func hit(_ point: CGPoint) -> Actor? {
        actors.filter { actor in
            guard actor.visible > 0.6, actor.mode != .leave, actor.mode != .board else { return false }
            let k = actor.scale
            return abs(point.x - actor.x) < max(24, actor.look.width * k + 6)
                && point.y < actor.y + 22 && point.y > actor.y - actor.z - (actor.look.height + 20) * k
        }
        .max { $0.y < $1.y }
    }

    /// True when the finger landed on someone.
    @discardableResult
    func touchBegan(at point: CGPoint) -> Bool {
        guard phase == .out || phase == .returning, let actor = hit(point) else { drag = nil; return false }
        drag = (actor, point, CGPoint(x: actor.x - point.x, y: actor.y - point.y), false)
        return true
    }

    /// True once this touch is carrying someone.
    @discardableResult
    func touchMoved(to point: CGPoint) -> Bool {
        guard var grab = drag else { return false }
        if hypot(point.x - grab.start.x, point.y - grab.start.y) > 8 { grab.moved = true }
        drag = grab
        guard grab.moved else { return false }
        let actor = grab.actor
        let spot = Self.inside(CGPoint(x: point.x + grab.offset.x, y: point.y + grab.offset.y))
        (actor.x, actor.y, actor.target) = (spot.x, spot.y, spot)
        (actor.nap, actor.mode, actor.moving, actor.chasingBall, actor.greeting) = (0, .idle, false, false, nil)
        actor.z = calm ? 0 : 26
        actor.vz = 0
        actor.happy = calm ? 0 : 0.3
        return true
    }

    /// A tap pokes. Reports who was tapped, so the view can bring up their card.
    @discardableResult
    func touchEnded(cancelled: Bool = false) -> Touch {
        guard let grab = drag else { return cancelled ? .none : .ground }
        drag = nil
        if grab.moved {
            grab.actor.wait = 2
            return .carried
        }
        guard !cancelled else { return .none }
        poke(grab.actor)
        return grab.actor.id == meID ? .me : .friend(grab.actor.id)
    }

    func poke(_ actor: Actor) {
        actor.nap = 0
        if !calm { (actor.vz, actor.squash, actor.happy) = (250, 0.25, 0.9) }
        actor.say = actor.look.lines.randomElement() ?? ""
        actor.sayLeft = 1.5
    }

    // MARK: Simulation

    func advance(to date: Date) {
        let elapsed = date.timeIntervalSince(last ?? date)
        last = date
        // A long gap is a pause, not a stretch of play to catch up on.
        advance(by: min(elapsed, 0.25))
    }

    func advance(by seconds: Double) {
        var left = min(max(seconds, 0), 5)
        while left > 0.0001 {
            step(min(left, Self.tick))
            left -= Self.tick
        }
    }

    private func step(_ dt: Double) {
        time += dt
        if phase != .inside {
            for actor in actors {
                step(actor, dt)
                arrive(actor)
            }
        }
        actors.removeAll { $0.gone }
        if !calm, phase == .out || phase == .returning { separate(CGFloat(dt)) }
        if !calm { stepBall(CGFloat(dt)) }

        if pageDragFrom == nil {
            pageOffset += (CGFloat(page) - pageOffset) * (calm ? 1 : min(1, CGFloat(dt) * 12))
        }

        phaseTime += dt
        switch phase {
        case .boarding:
            if phaseTime >= Self.boardLimit || actors.allSatisfy({ $0.mode != .board || $0.visible <= 0 }) {
                for actor in actors where actor.mode == .board { actor.visible = 0 }
                phase = .entering
                phaseTime = 0
                onIris()
            }
        case .entering:
            iris = min(1, CGFloat(phaseTime / Self.irisTime))
            if iris >= 1 { enter() }
        case .returning:
            if phaseTime >= 0.8 {
                phase = .out
                boardingID = nil
            }
        case .out, .inside: break
        }
    }

    private func step(_ actor: Actor, _ dt: Double) {
        let seconds = CGFloat(dt)
        actor.sayLeft -= dt
        if calm {
            (actor.z, actor.vz, actor.squash, actor.happy, actor.nap, actor.moving) = (0, 0, 0, 0, 0, false)
            if actor.mode != .board { settle(actor) }
            return
        }
        actor.squash *= exp(-7 * seconds)
        actor.happy -= dt
        if actor.nap > 0 { actor.nap -= dt }
        if actor.z > 0 || actor.vz != 0 {
            actor.z += actor.vz * seconds
            actor.vz -= 900 * seconds
            if actor.z <= 0 { (actor.z, actor.vz, actor.squash) = (0, 0, 0.28) }
        }
        if let drag, drag.actor === actor, drag.moved { return }

        let dx = actor.target.x - actor.x, dy = actor.target.y - actor.y, distance = hypot(dx, dy)
        actor.moving = distance > 4 && actor.nap <= 0
        if actor.moving {
            let speed: CGFloat = switch actor.mode {
            case .board: actor.rush
            case .chase: 105 * actor.look.speed
            case .come, .leave: 150 * actor.look.speed
            case .idle: 42 * actor.look.speed
            }
            let stride = min(distance, speed * seconds)
            actor.x += dx / distance * stride
            actor.y += dy / distance * stride
            actor.walk += seconds * (actor.mode == .idle ? 9 : 17)
            let way: CGFloat = dx > 0 ? 0.9 : dx < 0 ? -0.9 : 0
            actor.face += (way - actor.face) * min(1, seconds * 8)
            return
        }
        switch actor.mode {
        case .board: actor.visible = max(0, actor.visible - seconds * 6)
        case .leave: actor.gone = true
        default:
            guard actor.nap <= 0 else { return }
            if actor.mode != .idle {
                actor.mode = .idle
                actor.wait = .random(in: 0.4...1.5)
            }
            actor.wait -= dt
            // Nobody loiters on the pad, where they would hide the button.
            if !alone, actor.x > 252, actor.y > 612, actor.id != drag?.actor.id {
                actor.target = spot()
                actor.wait = .random(in: 1.5...4.5)
            } else if actor.wait <= 0 {
                wander(actor)
            }
        }
    }

    /// Reduce Motion: straight to wherever it was going.
    private func settle(_ actor: Actor) {
        if actor.mode == .leave { actor.gone = true }
        (actor.x, actor.y, actor.mode) = (actor.target.x, actor.target.y, actor.mode == .board ? .board : .idle)
    }

    private func wander(_ actor: Actor) {
        let roll = Double.random(in: 0..<1)
        if roll < 0.1, actor.id != meID, actors.filter({ $0.nap > 0 }).count < 2 {
            actor.nap = .random(in: 5...10)
        } else if roll < 0.45, hypot(ball.vx, ball.vy) < 20, !actors.contains(where: \.chasingBall) {
            actor.target = Self.inside(CGPoint(x: ball.x, y: ball.y - 2))
            actor.mode = .chase
            actor.chasingBall = true
        } else if roll < 0.62, let other = actors.randomElement(), other !== actor, other.nap <= 0, other.mode == .idle {
            actor.target = Self.inside(CGPoint(x: other.x + (actor.x < other.x ? -62 : 62), y: other.y))
            actor.mode = .chase
            actor.greeting = other
        } else {
            actor.target = spot()
        }
        actor.wait = .random(in: 1.5...4.5)
    }

    /// Kicks the ball or says hello once someone gets where they were going.
    private func arrive(_ actor: Actor) {
        guard !calm, actor.nap <= 0, actor.arrived else { return }
        if actor.chasingBall {
            actor.chasingBall = false
            if hypot(actor.x - ball.x, actor.y - ball.y) < 30, let other = actors.randomElement() {
                let angle = atan2(other.y - ball.y, other.x - ball.x + 0.1)
                (ball.vx, ball.vy, ball.vz) = (cos(angle) * 190, sin(angle) * 130, 230)
                (actor.squash, actor.happy) = (0.15, 0.5)
            }
        }
        if let other = actor.greeting {
            actor.greeting = nil
            if abs(other.x - actor.x) < 95, abs(other.y - actor.y) < 30, other.nap <= 0, other.mode != .board {
                (actor.vz, other.vz, actor.happy, other.happy) = (190, 230, 0.8, 0.8)
                actor.face = other.x > actor.x ? 1 : -1
                other.face = -actor.face
            }
        }
    }

    private func separate(_ dt: CGFloat) {
        for a in actors where (a.mode == .idle || a.mode == .chase) && a.nap <= 0 && drag?.actor !== a {
            for b in actors where b !== a {
                let dx = a.x == b.x ? 0.5 : a.x - b.x, dy = (a.y - b.y) * 1.5, distance = hypot(dx, dy)
                guard distance < 78 else { continue }
                let push = (78 - distance) * 1.6 * dt
                let moved = Self.inside(CGPoint(x: a.x + dx / distance * push, y: a.y + dy / distance * push * 0.8))
                a.target = Self.inside(CGPoint(x: a.target.x + moved.x - a.x, y: a.target.y + moved.y - a.y))
                (a.x, a.y) = (moved.x, moved.y)
            }
        }
    }

    private func stepBall(_ dt: CGFloat) {
        ball.x += ball.vx * dt
        ball.y += ball.vy * dt
        ball.spin += ball.vx * dt / 10
        ball.z += ball.vz * dt
        ball.vz -= 700 * dt
        if ball.z < 0 {
            ball.z = 0
            ball.vz = ball.vz < -60 ? -ball.vz * 0.55 : 0
        }
        let friction = exp(-1.1 * dt)
        ball.vx *= friction
        ball.vy *= friction
        if ball.x < 30 || ball.x > 360 { ball.vx *= -1; ball.x = min(max(ball.x, 30), 360) }
        if ball.y < 475 || ball.y > 710 { ball.vy *= -1; ball.y = min(max(ball.y, 475), 710) }
    }

    /// Somewhere to walk to, clear of the pad and preferably of everyone else.
    private func spot() -> CGPoint {
        var point = CGPoint.zero
        var tries = 0
        repeat {
            point = CGPoint(x: .random(in: 45...345), y: .random(in: 475...705))
            tries += 1
        } while tries < 30 && ((point.x > 235 && point.y > 595)
            || (tries < 12 && actors.contains(where: { hypot($0.target.x - point.x, ($0.target.y - point.y) * 1.4) < 80 })))
        return point
    }
}
