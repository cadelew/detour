import SwiftUI

/// What a quest leaves in the room, one per category.
enum Keepsake: CaseIterable {
    case croissant, cone, pigeon, splat, bust, ball

    init?(category: String) {
        switch category {
        case "food": self = .croissant
        case "outdoors": self = .cone
        case "social": self = .pigeon
        case "creative": self = .splat
        case "culture": self = .bust
        case "sports": self = .ball
        default: return nil
        }
    }

    var spot: CGPoint {
        switch self {
        case .croissant: CGPoint(x: 256, y: 612)
        case .cone: CGPoint(x: 36, y: 668)
        case .pigeon: CGPoint(x: 330, y: 394)
        case .splat: CGPoint(x: 164, y: 520)
        case .bust: CGPoint(x: 100, y: 478)
        case .ball: CGPoint(x: 364, y: 640)
        }
    }

    var comment: String {
        switch self {
        case .croissant: "That is a bed now."
        case .cone: "we found a hat!"
        case .pigeon: "it moved in"
        case .splat: "art"
        case .bust: "he's judging us"
        case .ball: "BALL"
        }
    }
}

/// Decides where each piece of lore belongs in the room.
struct DenLayout: Equatable {
    static let handLimit = 4
    static let wallLimit = 6

    /// Yours, and not yet slapped on the wall from this phone.
    var hand: [String] = []
    /// Lore ID to the member whose alien is holding it up for your vote.
    var held: [String: String] = [:]
    var wall: [String] = []

    init(den: Den, members: [String], userId: String, hung: Set<String>) {
        hand = Array(den.lore.filter { $0.userId == userId && !hung.contains($0.id) }.prefix(Self.handLimit)).map(\.id)
        var free = members.filter { $0 != userId }
        for lore in DenLogic.needsVote(den, userId: userId) {
            // Someone who isn't on stage still gets their photo shown, by whoever has a hand free.
            guard let holder = free.first(where: { $0 == lore.userId }) ?? (members.contains(lore.userId) ? nil : free.first) else { continue }
            held[lore.id] = holder
            free.removeAll { $0 == holder }
        }
        wall = Array(den.lore.map(\.id).filter { !hand.contains($0) && held[$0] == nil }.prefix(Self.wallLimit))
    }
}

/// What this phone remembers about a den: photos already hung, where, and the energy last seen.
struct DenRoomStore {
    var defaults: UserDefaults = .standard
    let userId: String
    let crewId: String

    private func key(_ name: String) -> String { "den.\(name).\(userId).\(crewId)" }

    var hung: Set<String> {
        get { Set(defaults.stringArray(forKey: key("hung")) ?? []) }
        nonmutating set { defaults.set(newValue.sorted(), forKey: key("hung")) }
    }

    var energy: Int {
        get { defaults.integer(forKey: key("energy")) }
        nonmutating set { defaults.set(newValue, forKey: key("energy")) }
    }

    var spots: [String: [Double]] {
        get { defaults.dictionary(forKey: key("spots")) as? [String: [Double]] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: key("spots")) }
    }
}

/// The den's moving parts: aliens, photos, energy. Runs in fixed steps on a 390×844 stage.
@MainActor
final class DenStage {
    static let size = CGSize(width: 390, height: 844)
    static let seat: CGFloat = 548
    static let slots = [CGPoint(x: 72, y: 242), CGPoint(x: 178, y: 234), CGPoint(x: 284, y: 244),
                        CGPoint(x: 70, y: 362), CGPoint(x: 170, y: 354), CGPoint(x: 262, y: 360)]

    final class Actor {
        let id: String
        let handle: String
        let look: AlienLook
        let scale: CGFloat
        let floor: CGFloat
        var x: CGFloat, y: CGFloat, vx: CGFloat = 0, vy: CGFloat = 0
        var airborne = false, seated = false, bouncing = false, fallingThrough = false
        var squash: CGFloat = 0, squashV: CGFloat = 0, squashTo: CGFloat = 0
        var lean: CGFloat = 0, leanV: CGFloat = 0, spin: CGFloat = 0
        var grip: CGPoint?
        var goal: CGFloat?
        var hurrying = false, cheers = 0
        var think = Double.random(in: 1.5...5), blink = Double.random(in: 1...4)
        var pose: AlienPose
        var mood: AlienMouth?, moodLeft = 0.0
        var pokes = 0, pokeLeft = 0.0
        var speech = "", speechLeft = 0.0

        var height: CGFloat { look.height * scale }
        var width: CGFloat { look.width * scale }

        init(id: String, handle: String, look: AlienLook, x: CGFloat, floor: CGFloat, scale: CGFloat) {
            (self.id, self.handle, self.look, self.x, self.floor, self.scale) = (id, handle, look, x, floor, scale)
            y = floor
            pose = AlienPose(lid: look.restingLid, mouth: look.restingMouth)
        }

        func feel(_ mouth: AlienMouth, _ seconds: Double) { mood = mouth; moodLeft = seconds }
        func say(_ line: String, _ seconds: Double = 1.4) { speech = line; speechLeft = seconds }
        func jump(_ speed: CGFloat, across: CGFloat = 0) { vy = -speed; vx = across; airborne = true; seated = false; squashV += 5 }
    }

    enum PhotoPlace: Equatable { case hand, held(String), dragged, flying, wall }

    final class Photo {
        var lore: Lore
        var place: PhotoPlace
        var at: CGPoint
        var angle: CGFloat = 0, spinV: CGFloat = 0, rest = CGFloat.random(in: -7...7), zoom: CGFloat = 1
        var grip = CGPoint.zero, from = CGPoint.zero, to = CGPoint.zero, flight: CGFloat = 0, power: CGFloat = 0.5
        var wasOnWall = false
        init(lore: Lore, place: PhotoPlace, at: CGPoint) { (self.lore, self.place, self.at) = (lore, place, at) }
    }

    final class Thing {
        let kind: Keepsake
        var y: CGFloat, vy: CGFloat = 0, squash: CGFloat = 0, squashV: CGFloat = 0, landed: Bool
        init(_ kind: Keepsake, dropped: Bool) {
            self.kind = kind
            landed = !dropped || kind == .splat
            y = landed ? kind.spot.y : -60
            if dropped, kind == .splat { squash = -0.9 }
        }
    }

    struct Bit { var at: CGPoint, v: CGPoint, r: CGFloat, life: Double, age = 0.0, color: Color }
    struct Spark { var at: CGPoint, v: CGPoint, age = 0.0, index: Int, worth: Int }
    struct Plank { var at: CGPoint, angle: CGFloat, v = CGPoint.zero, spin: CGFloat = 0, falling = false }

    private(set) var actors: [Actor] = []
    private var castLooks: [Companion?] = []
    private(set) var photos: [Photo] = []
    private(set) var things: [Thing] = []
    private(set) var bits: [Bit] = []
    private(set) var sparks: [Spark] = []
    private(set) var planks = [Plank(at: CGPoint(x: 330, y: 474), angle: -13), Plank(at: CGPoint(x: 330, y: 530), angle: 10)]
    private(set) var kitchenOpen = false
    private(set) var doorSwing: CGFloat = 0
    private(set) var energy: CGFloat = 0
    private(set) var barPop: CGFloat = 0
    private(set) var shake: CGFloat = 0
    private(set) var couchDip: CGFloat = 0

    /// Where the energy bar sits, which depends on the phone's top inset.
    var barY: CGFloat = 130
    var calm = false {
        didSet { if calm { actors.forEach { $0.bouncing = false } } }
    }
    let sound = DenSound()
    var onOpen: (Lore) -> Void = { _ in }
    var onKitchenParty: () -> Void = {}

    private(set) var den: Den?
    private var store: DenRoomStore?
    private var arrived = 0, unreleased = 0
    private var partyPending = false
    private var clock = 0.0, last: Date?
    private var queue: [(at: Double, run: () -> Void)] = []
    private var focus: CGPoint?, focusLeft = 0.0
    private var couchV: CGFloat = 0
    private var grabbed: Grab?

    private enum Target { case actor(Actor), photo(Photo), thing(Thing) }
    private struct Grab { var target: Target; var start: CGPoint; var offset: CGPoint; var moved = false }

    var handIsEmpty: Bool { !photos.contains { $0.place == .hand || $0.place == .dragged } }

    /// The copy under the bar follows the energy on screen, not what the server already counted.
    var shownDen: Den? {
        guard var shown = den else { return nil }
        shown.energy = min(shown.energy, Int(energy.rounded()))
        shown.kitchen = kitchenOpen
        if !kitchenOpen { shown.energy = min(shown.energy, shown.goal) }
        return shown
    }

    // MARK: Data in

    func update(den: Den, members: [Member], userId: String, celebrate: Bool, store: DenRoomStore, companion: Companion? = nil) {
        let first = self.den == nil
        self.den = den
        self.store = store
        let cast = Array(members.prefix(5))
        let looks = cast.map { $0.id == userId ? companion : $0.alien }
        if actors.map(\.id) != cast.map(\.id) || castLooks != looks {
            castLooks = looks
            castActors(cast, companions: looks)
        }
        let layout = DenLayout(den: den, members: cast.map(\.id), userId: userId, hung: store.hung)
        let byId = Dictionary(uniqueKeysWithValues: den.lore.map { ($0.id, $0) })

        photos.removeAll { photo in
            let busy = photo.place == .dragged || photo.place == .flying
            let gone = byId[photo.lore.id] == nil || (!busy && !layout.wall.contains(photo.lore.id) && !layout.hand.contains(photo.lore.id) && layout.held[photo.lore.id] == nil)
            if gone { puff(photo.at, 8, .white) }
            return gone
        }
        for photo in photos { if let lore = byId[photo.lore.id] { photo.lore = lore } }
        for id in layout.wall.reversed() {
            guard let lore = byId[id] else { continue }
            if let photo = photo(id) {
                if case .held = photo.place { throwPhoto(photo, to: freeSlot(), power: 0.7) }
            } else {
                let saved = store.spots[id].flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
                let spot = Self.onWall(saved ?? freeSlot())
                let photo = Photo(lore: lore, place: .wall, at: spot)
                photo.angle = photo.rest
                photos.append(photo)
            }
        }
        for (id, holder) in layout.held {
            guard let lore = byId[id] else { continue }
            if let photo = photo(id) {
                if case .held = photo.place { photo.place = .held(holder) }
            } else {
                photos.append(Photo(lore: lore, place: .held(holder), at: heldSpot(holder)))
            }
        }
        for id in layout.hand where photo(id) == nil {
            if let lore = byId[id] { photos.append(Photo(lore: lore, place: .hand, at: CGPoint(x: 195, y: 930))) }
        }
        for lore in den.lore where !layout.hand.contains(lore.id) { addThing(for: lore, dropped: !first) }

        if first {
            arrived = min(store.energy, den.energy)
            energy = CGFloat(arrived)
            if den.kitchen, !celebrate { openKitchen(quietly: true) }
        }
        if celebrate { partyPending = true }
        unreleased = max(0, den.energy - arrived - sparks.reduce(0) { $0 + $1.worth })
        if handIsEmpty, unreleased > 0 {
            after(first ? 0.8 : 0.3) { [weak self] in
                guard let self, self.handIsEmpty else { return }
                self.release(from: self.photos.last { $0.place == .wall }?.at ?? CGPoint(x: 195, y: 300))
            }
        }
        if first, let bouncer = actors.first(where: { a in !photos.contains { $0.place == .held(a.id) } }), !calm {
            bouncer.x = 118; bouncer.y = Self.seat - 90; bouncer.airborne = true; bouncer.bouncing = true
        }
    }

    private func castActors(_ members: [Member], companions: [Companion?]) {
        let scale: CGFloat = members.count > 3 ? 0.78 : 1
        let floors: [CGFloat] = [694, 682, 664, 676, 690]
        let step = 340 / CGFloat(max(1, members.count))
        for photo in photos { if case .held = photo.place { photo.place = .wall; photo.to = Self.onWall(photo.at); photo.at = photo.to } }
        actors = members.enumerated().map { index, member in
            var look = Alien.forMember(at: index).look
            if index == 3 { look.color = Color(denHex: 0x8CC476); look.shade = Color(denHex: 0x73AD5D) }
            if index == 4 { look.color = Color(denHex: 0xEE9CC4); look.shade = Color(denHex: 0xDB7FAD) }
            if let companion = companions[index] { look = companion.look }
            return Actor(id: member.id, handle: member.handle, look: look, x: 25 + step * (CGFloat(index) + 0.5), floor: floors[index], scale: scale)
        }
    }

    private func addThing(for lore: Lore, dropped: Bool) {
        guard let kind = Keepsake(category: lore.category), !things.contains(where: { $0.kind == kind }) else { return }
        things.append(Thing(kind, dropped: dropped))
        guard dropped else { return }
        if kind == .splat { sound.slap(0.3); puff(kind.spot, 12, Color(denHex: 0xF27FB2)) }
        after(0.9) { [weak self] in
            guard let self else { return }
            self.lookAt(CGPoint(x: kind.spot.x, y: kind.spot.y - 30), 1.8)
            self.actors.forEach { $0.feel(.oh, 0.8) }
            self.actors.randomElement()?.say(kind.comment, 2.4)
        }
    }

    private func photo(_ id: String) -> Photo? { photos.first { $0.lore.id == id } }

    private func freeSlot() -> CGPoint {
        let taken = photos.compactMap { $0.place == .wall ? $0.at : $0.place == .flying ? $0.to : nil }
        func gap(_ slot: CGPoint) -> CGFloat { taken.map { hypot($0.x - slot.x, $0.y - slot.y) }.min() ?? 999 }
        return Self.slots.first { gap($0) > 80 } ?? Self.slots.max { gap($0) < gap($1) }!
    }

    static func onWall(_ point: CGPoint) -> CGPoint {
        let x = min(max(point.x, 62), 328)
        return CGPoint(x: x, y: min(max(point.y, 230), x > 268 ? 282 : 400))
    }

    private func heldSpot(_ holder: String) -> CGPoint {
        guard let actor = actors.first(where: { $0.id == holder }) else { return CGPoint(x: 195, y: 500) }
        return CGPoint(x: actor.x, y: actor.y - actor.height * (1 + actor.squash) - 44)
    }

    // MARK: Touch

    func touchBegan(at point: CGPoint) {
        guard let target = hit(point) else { return }
        var offset = CGPoint.zero
        switch target {
        case .photo(let photo):
            offset = CGPoint(x: photo.at.x - point.x, y: photo.at.y - point.y)
            photo.spinV += 60
        case .actor(let actor):
            actor.squashTo = -0.2
            actor.feel(.oh, 0.4)
        case .thing(let thing):
            nudge(thing)
        }
        grabbed = Grab(target: target, start: point, offset: offset)
    }

    func touchMoved(to point: CGPoint) {
        guard var grab = grabbed else { return }
        if !grab.moved, hypot(point.x - grab.start.x, point.y - grab.start.y) > 9 {
            grab.moved = true
            switch grab.target {
            case .actor(let actor):
                actor.squashTo = 0.16; actor.goal = nil; actor.bouncing = false; actor.airborne = true; actor.seated = false
                sound.whee(actor.look.pitch)
                actors.removeAll { $0 === actor }; actors.append(actor)
            case .photo(let photo) where photo.place == .hand || photo.place == .wall:
                photo.wasOnWall = photo.place == .wall
                photo.place = .dragged
                photos.removeAll { $0 === photo }; photos.append(photo)
                sound.pickup()
            default: break
            }
        }
        if grab.moved {
            switch grab.target {
            case .actor(let actor): actor.grip = CGPoint(x: min(max(point.x, 20), 370), y: min(max(point.y, 60), 830))
            case .photo(let photo): photo.grip = CGPoint(x: point.x + grab.offset.x, y: point.y + grab.offset.y)
            case .thing: break
            }
        }
        grabbed = grab
    }

    /// `velocity` is in stage points per second.
    func touchEnded(at point: CGPoint, velocity: CGPoint, cancelled: Bool = false) {
        guard let grab = grabbed else { return }
        grabbed = nil
        switch grab.target {
        case .actor(let actor):
            actor.squashTo = 0
            guard actor.grip != nil else {
                if !cancelled { poke(actor, from: point.x) }
                return
            }
            actor.grip = nil
            actor.vx = min(max(velocity.x, -1100), 1100)
            actor.vy = min(max(velocity.y, -1300), 900)
            actor.airborne = true
            actor.feel(actor.look.restingMouth == .smirk ? .smirk : actor.look.restingMouth == .wobble ? .oh : .open, 1.6)
            if hypot(actor.vx, actor.vy) > 450 { actor.say(actor.look.flying); sound.whee(actor.look.pitch * 1.1) }
        case .photo(let photo):
            if photo.place == .dragged {
                let aim = CGPoint(x: photo.grip.x + velocity.x * 0.1, y: photo.grip.y + velocity.y * 0.16)
                if photo.wasOnWall || (!cancelled && aim.y < 480) {
                    throwPhoto(photo, to: aim, power: min(max(hypot(velocity.x, velocity.y) / 1600, 0.25), 1))
                } else {
                    photo.place = .hand
                    actors.forEach { $0.feel(.grump, 0.9) }
                    actors.randomElement()?.say("Aw.")
                }
            } else if !cancelled {
                activate(photo)
            }
        case .thing: break
        }
    }

    func activate(_ photo: Photo) {
        switch photo.place {
        case .hand: throwPhoto(photo, to: freeSlot(), power: 0.5)
        case .wall, .held: onOpen(photo.lore)
        case .dragged, .flying: break
        }
    }

    private func hit(_ point: CGPoint) -> Target? {
        func over(_ photo: Photo) -> Bool { abs(photo.at.x - point.x) < 48 && abs(photo.at.y + 2 - point.y) < 56 }
        if let photo = photos.last(where: { $0.place == .hand && over($0) }) { return .photo(photo) }
        if let photo = photos.last(where: { if case .held = $0.place { return over($0) }; return false }) { return .photo(photo) }
        if let actor = actors.last(where: { abs($0.x - point.x) < $0.width + 8 && point.y < $0.y + 10 && point.y > $0.y - $0.height - 8 }) { return .actor(actor) }
        if let thing = things.last(where: { abs($0.kind.spot.x - point.x) < 36 && point.y < $0.y + 24 && point.y > $0.y - 56 }) { return .thing(thing) }
        if let photo = photos.last(where: { $0.place == .wall && over($0) }) { return .photo(photo) }
        return nil
    }

    private func nudge(_ thing: Thing) {
        thing.squashV -= 8
        sound.poke(thing.kind == .pigeon ? 700 : 240)
        puff(CGPoint(x: thing.kind.spot.x, y: thing.y - 20), 4, .white)
    }

    func poke(_ actor: Actor, from x: CGFloat? = nil) {
        actor.goal = nil
        actor.pokes += 1
        actor.pokeLeft = 1.6
        let away: CGFloat = (x ?? actor.x - 1) < actor.x ? 1 : -1, look = actor.look
        actor.squashV -= 9
        actor.leanV += away * .random(in: 180...300)
        sound.poke(look.pitch * (1 + Double(min(actor.pokes, 8)) * 0.07))
        puff(CGPoint(x: actor.x, y: actor.y - actor.height * 0.6), 5, look.color)
        if actor.pokes >= 6 {
            actor.pokes = 0
            actor.say(look.fedUp, 2.2)
            sound.whee(look.pitch)
            switch look.restingMouth {
            case .smirk: actor.squashV += 16; actor.feel(.grump, 3); actor.goal = actor.x > 195 ? 50 : 340
            case .wobble: actor.jump(620, across: away * 260); actor.feel(.oh, 2); actor.goal = away > 0 ? 345 : 45
            default: actor.jump(900); actor.spin = calm ? 0 : 720; actor.feel(.open, 2)
            }
            return
        }
        actor.say(look.lines[actor.pokes - 1])
        switch look.restingMouth {
        case .smirk: actor.feel(actor.pokes > 2 ? .grump : .smirk, 1.4)
        case .wobble: actor.feel(.oh, 1); if !actor.airborne { actor.jump(320, across: away * 70) }
        default: actor.feel(.open, 1); if !actor.airborne { actor.jump(260 + CGFloat(actor.pokes) * 60) }
        }
    }

    // MARK: Photos and energy

    private func throwPhoto(_ photo: Photo, to target: CGPoint, power: CGFloat) {
        photo.from = photo.at
        photo.to = Self.onWall(target)
        photo.flight = 0
        photo.power = power
        photo.place = .flying
        photo.rest = .random(in: -7...7)
    }

    private func slap(_ photo: Photo) {
        photo.place = .wall
        photo.zoom = 1
        photo.spinV = .random(in: -500...500)
        sound.slap(photo.power)
        if !calm { shake = 5 + photo.power * 8 }
        puff(photo.at, 10 + Int(photo.power * 12), .white, speed: 340)
        for other in photos where other !== photo && other.place == .wall { other.spinV += .random(in: -260...260) }
        things.forEach { $0.squashV -= 3 }
        lookAt(photo.at, 3)
        let moving = photo.wasOnWall
        photo.wasOnWall = false
        let runners = actors.filter { a in a.grip == nil && !photos.contains { $0.place == .held(a.id) } }.sorted { $0.x < $1.x }
        let gap: CGFloat = actors.count > 3 ? 66 : 88
        let reach = 60 + gap * CGFloat(max(0, runners.count - 1)) / 2
        let middle = min(max(photo.at.x, reach), max(reach, Self.size.width - reach))
        for (index, actor) in runners.enumerated() {
            actor.bouncing = false
            actor.hurrying = true
            actor.goal = middle + (CGFloat(index) - CGFloat(runners.count - 1) / 2) * gap
            actor.cheers = moving ? 1 : 3
            actor.feel(.oh, 0.5)
            if !actor.airborne, !actor.seated { actor.jump(260) }
        }
        store?.spots[photo.lore.id] = [Double(photo.at.x), Double(photo.at.y)]
        guard !moving else { return }
        store?.hung.insert(photo.lore.id)
        after(0.35) { [weak self] in
            self?.actors.randomElement()?.say(["ooooh", "that is so us", "I was there!", "frame it!"].randomElement()!, 1.6)
        }
        after(1.7) { [weak self] in self?.addThing(for: photo.lore, dropped: true) }
        release(from: photo.at)
    }

    /// Sends waiting energy to the bar, split evenly over the photos still to be hung.
    private func release(from point: CGPoint) {
        let waiting = photos.filter { $0.place == .hand || $0.place == .dragged }.count
        let amount = waiting == 0 ? unreleased : unreleased / (waiting + 1)
        guard amount > 0 else { return }
        unreleased -= amount
        let count = min(10, amount)
        for index in 0..<count {
            let worth = amount / count + (index < amount % count ? 1 : 0)
            let angle = CGFloat.random(in: 0...(2 * .pi))
            var spark = Spark(at: point, v: CGPoint(x: cos(angle) * 330, y: sin(angle) * 330), index: index, worth: worth)
            spark.age = -0.12 - Double(index) * 0.055
            sparks.append(spark)
        }
    }

    private func openKitchen(quietly: Bool) {
        kitchenOpen = true
        if quietly {
            planks = []
            doorSwing = 1
            return
        }
        sound.fanfare()
        shake = calm ? 0 : 12
        for index in planks.indices {
            planks[index].falling = true
            planks[index].v = CGPoint(x: index == 0 ? -110 : 120, y: -260)
            planks[index].spin = index == 0 ? -260 : 300
        }
        actors.forEach { $0.cheers = 6; $0.feel(.open, 3) }
        lookAt(CGPoint(x: 330, y: 480), 3)
        puff(CGPoint(x: 330, y: 480), 26, Color(denHex: 0xFFE08A), speed: 420)
        actors.first?.say("SNACKS", 2.4)
        onKitchenParty()
    }

    // MARK: Simulation

    func advance(to date: Date) {
        var elapsed = min(0.1, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        while elapsed > 0.0001 {
            step(min(elapsed, 1 / 90))
            elapsed -= 1 / 90
        }
    }

    private func after(_ seconds: Double, _ run: @escaping () -> Void) { queue.append((clock + seconds, run)) }
    private func lookAt(_ point: CGPoint, _ seconds: Double) { focus = point; focusLeft = seconds }

    private func puff(_ at: CGPoint, _ count: Int, _ color: Color, speed: CGFloat = 190) {
        for _ in 0..<(calm ? min(count, 3) : count) {
            let angle = CGFloat.random(in: 0...(2 * .pi)), v = CGFloat.random(in: 0.4...1) * speed
            bits.append(Bit(at: at, v: CGPoint(x: cos(angle) * v, y: sin(angle) * v - 60), r: .random(in: 3...7), life: .random(in: 0.3...0.6), color: color))
        }
    }

    func step(_ seconds: Double) {
        let dt = CGFloat(seconds)
        clock += seconds
        focusLeft -= seconds
        let due = queue.filter { $0.at <= clock }
        queue.removeAll { $0.at <= clock }
        due.forEach { $0.run() }
        if let photo = photos.first(where: { $0.place == .dragged }) { lookAt(photo.at, 0.2) }

        for actor in actors { step(actor, dt) }
        for photo in photos { step(photo, dt) }
        for thing in things { step(thing, dt) }
        couchV += (-couchDip * 300 - couchV * 14) * dt
        couchDip = min(max(couchDip + couchV * dt, -5), 16)
        shake = shake < 0.3 ? 0 : shake * exp(-dt * 9)
        barPop *= exp(-dt * 12)
        if kitchenOpen { doorSwing += (1 - doorSwing) * min(1, dt * 4) }
        for index in planks.indices where planks[index].falling {
            planks[index].v.y += 1700 * dt
            planks[index].at.x += planks[index].v.x * dt
            planks[index].at.y += planks[index].v.y * dt
            planks[index].angle += planks[index].spin * dt
        }
        planks.removeAll { $0.at.y > 1200 }
        stepSparks(dt)
        energy += (CGFloat(arrived) - energy) * min(1, dt * 14)
        for index in bits.indices {
            bits[index].age += seconds
            bits[index].at.x += bits[index].v.x * dt
            bits[index].at.y += bits[index].v.y * dt
            bits[index].v.x *= 1 - dt * 3
            bits[index].v.y += 300 * dt
        }
        bits.removeAll { $0.age >= $0.life }
        if partyPending, !kitchenOpen, sparks.isEmpty, unreleased == 0 {
            partyPending = false
            after(0.6) { [weak self] in self?.openKitchen(quietly: false) }
        }
    }

    var barEnd: CGFloat {
        guard let den, den.goal > 0 else { return 38 }
        return 22 + 346 * min(1, max(0.05, energy / CGFloat(den.goal)))
    }

    private func stepSparks(_ dt: CGFloat) {
        let goal = CGPoint(x: barEnd, y: barY)
        var landed = 0
        for index in sparks.indices {
            sparks[index].age += Double(dt)
            guard sparks[index].age > 0 else { continue }
            let pull = min(1, max(0, CGFloat(sparks[index].age) - 0.18) * 3), drag = exp(-dt * (4 + pull * 5))
            sparks[index].v.x *= drag
            sparks[index].v.y *= drag
            sparks[index].at.x += sparks[index].v.x * dt + (goal.x - sparks[index].at.x) * pull * dt * 9
            sparks[index].at.y += sparks[index].v.y * dt + (goal.y - sparks[index].at.y) * pull * dt * 9
        }
        sparks.removeAll { spark in
            guard spark.age > 0, hypot(goal.x - spark.at.x, goal.y - spark.at.y) < 16 || spark.age > 2 else { return false }
            arrived += spark.worth
            landed += 1
            sound.tick(spark.index)
            return true
        }
        if landed > 0 {
            barPop = 1
            puff(goal, 3 * landed, DenPalette.lime, speed: 120)
            store?.energy = arrived
        }
    }

    private func step(_ thing: Thing, _ dt: CGFloat) {
        if !thing.landed {
            thing.vy += 2300 * dt
            thing.y += thing.vy * dt
            if thing.y >= thing.kind.spot.y {
                thing.y = thing.kind.spot.y
                sound.land(1200)
                if !calm { shake = max(shake, 5) }
                thing.squashV -= 9
                puff(CGPoint(x: thing.kind.spot.x, y: thing.y), 8, Color(denHex: 0xF6E0C0))
                if thing.vy > 500 { thing.vy *= -0.3 } else { thing.landed = true }
            }
        }
        thing.squashV += (-thing.squash * 380 - thing.squashV * 12) * dt
        thing.squash += thing.squashV * dt
    }

    private func step(_ photo: Photo, _ dt: CGFloat) {
        switch photo.place {
        case .hand:
            let hand = photos.filter { $0.place == .hand }
            let offset = CGFloat(hand.firstIndex { $0 === photo } ?? 0) - CGFloat(hand.count - 1) / 2, k = min(1, dt * 13)
            photo.at.x += (195 + offset * 66 - photo.at.x) * k
            photo.at.y += (786 + offset * offset * 5 - photo.at.y) * k
            photo.angle += (offset * 7 - photo.angle) * k
            photo.zoom += (1 - photo.zoom) * k
        case .held(let holder):
            let spot = heldSpot(holder), k = min(1, dt * 26)
            photo.at.x += (spot.x - photo.at.x) * k
            photo.at.y += (spot.y - photo.at.y) * k
            photo.angle = CGFloat(sin(clock * 3)) * 5
            photo.zoom += (0.84 - photo.zoom) * k
        case .dragged:
            let k = min(1, dt * 30), dx = photo.grip.x - photo.at.x
            photo.at.x += dx * k
            photo.at.y += (photo.grip.y - photo.at.y) * k
            photo.angle += (min(max(dx * 1.6, -28), 28) - photo.angle) * min(1, dt * 14)
            photo.zoom += (1.22 - photo.zoom) * min(1, dt * 14)
        case .flying:
            photo.flight = min(1, photo.flight + dt / 0.17)
            let t = photo.flight * photo.flight
            photo.at = CGPoint(x: photo.from.x + (photo.to.x - photo.from.x) * t, y: photo.from.y + (photo.to.y - photo.from.y) * t)
            photo.angle += (photo.rest - photo.angle) * t
            photo.zoom = 1.35 - 0.35 * t
            if photo.flight >= 1 { slap(photo) }
        case .wall:
            photo.spinV += ((photo.rest - photo.angle) * 170 - photo.spinV * 7) * dt
            photo.angle += photo.spinV * dt
        }
    }

    private func step(_ actor: Actor, _ dt: CGFloat) {
        let holdingUp = photos.contains { $0.place == .held(actor.id) }
        let excited = photos.contains { $0.place == .dragged }
        actor.squashV += ((actor.squashTo - actor.squash) * 420 - actor.squashV * 13) * dt
        actor.squash = min(max(actor.squash + actor.squashV * dt, -0.5), 0.6)
        let leanTo = actor.grip.map { min(max(($0.x - actor.x) * 1.8, -40), 40) } ?? 0
        actor.leanV += ((leanTo - actor.lean) * 150 - actor.leanV * 9) * dt
        actor.lean += actor.leanV * dt
        actor.spin = max(0, actor.spin - dt * 620)
        let before = actor.y
        var arm: CGFloat = 0, stride: CGFloat = 0

        if let grip = actor.grip {
            let k = min(1, dt * 22)
            actor.x += (grip.x - actor.x) * k
            actor.y += (grip.y + actor.height * 0.75 - actor.y) * k
            arm = 140
            stride = CGFloat(sin(clock * 22)) * 32
        } else if actor.airborne {
            actor.vy += 2300 * dt
            actor.x += actor.vx * dt
            actor.y += actor.vy * dt
            arm = min(max(40 + actor.vy * 0.12, 20), 150)
            if actor.x < 34 || actor.x > 356 {
                actor.x = min(max(actor.x, 34), 356)
                if abs(actor.vx) > 200 {
                    sound.land(700)
                    actor.leanV += actor.vx * 0.4
                    puff(CGPoint(x: actor.x, y: actor.y - actor.height / 2), 4, .white)
                }
                actor.vx *= -0.55
            }
            let onCouch = !actor.fallingThrough && actor.vy > 0 && before <= Self.seat + 1 && actor.y >= Self.seat && actor.x > 38 && actor.x < 204
            if onCouch || actor.y >= actor.floor { land(actor, onCouch: onCouch) }
        } else if actor.seated, actor.bouncing, actor.goal == nil {
            actor.jump(430, across: actor.x < 80 ? 35 : actor.x > 165 ? -35 : .random(in: -30...30))
            actor.feel(.open, 0.6)
        } else if let goal = actor.goal {
            if actor.seated {
                actor.fallingThrough = true
                actor.jump(280, across: min(max((goal - actor.x) * 2, -180), 180))
            } else {
                let distance = goal - actor.x, speed = (actor.hurrying ? 330 : 90) * actor.look.speed
                if abs(distance) < 5 {
                    actor.goal = nil
                    actor.hurrying = false
                    actor.squashV -= 3
                } else {
                    let way: CGFloat = distance < 0 ? -1 : 1
                    actor.x += way * min(speed * dt, abs(distance))
                    actor.leanV += way * speed * dt * 1.2
                    stride = sin(actor.x * 0.22) * 32
                }
            }
        } else if actor.cheers > 0 {
            actor.cheers -= 1
            actor.jump(.random(in: 330...470))
            actor.feel(.open, 0.8)
        } else if excited, !calm {
            arm = 125
            if .random(in: 0...1) < dt * 1.6 { actor.jump(210) }
        } else {
            actor.think -= Double(dt)
            if actor.think < 0 { wander(actor, holdingUp: holdingUp) }
        }
        if holdingUp, actor.grip == nil { arm = 160 }

        if !actor.airborne, actor.grip == nil, !actor.seated {
            for other in actors where other !== actor && other.grip == nil && !other.seated && !other.airborne {
                let gap = actor.x - other.x, room = (actor.width + other.width) * 0.86
                if abs(gap) < room { actor.x = min(max(actor.x + (gap < 0 ? -1 : 1) * (room - abs(gap)) * dt * 5, min(actor.width + 4, actor.x)), max(Self.size.width - actor.width - 4, actor.x)) }
            }
        }
        face(actor, dt, excited: excited)
        actor.pose.arm += (arm - actor.pose.arm) * min(1, dt * 16)
        actor.pose.wave = actor.pose.arm > 90 && !holdingUp ? CGFloat(sin(clock * 22)) * 14 : 0
        actor.pose.stride = stride
    }

    private func land(_ actor: Actor, onCouch: Bool) {
        let speed = actor.vy
        actor.y = onCouch ? Self.seat : actor.floor
        actor.squashV -= min(max(speed / 70, 2), 15)
        actor.vx *= 0.45
        // Idle hops stay silent so the den doesn't thump forever.
        if speed > 480 { sound.land(speed) }
        if onCouch {
            couchV += speed * 0.25
            if speed > 460 { actor.vy = -speed * 0.72; return }
            actor.seated = true
        } else {
            puff(CGPoint(x: actor.x, y: actor.y), speed > 600 ? 7 : 3, Color(denHex: 0xF6E0C0))
            actor.fallingThrough = false
            if speed > 620 { actor.vy = -speed * 0.33; return }
            actor.vx = 0
        }
        actor.airborne = false
        actor.vy = 0
    }

    private func wander(_ actor: Actor, holdingUp: Bool) {
        actor.think = .random(in: 3...7)
        if holdingUp { actor.say("Is it canon?", 2); if !calm { actor.jump(200) }; return }
        guard !calm else { return }
        let roll = Double.random(in: 0...1)
        if roll < 0.55 {
            actor.goal = min(max(actor.x + .random(in: -90...90), actor.width + 6), Self.size.width - actor.width - 6)
        } else if roll < 0.75, actor.look.restingMouth == .smile, !actor.seated {
            actor.bouncing = true
            actor.jump(900, across: min(max((120 - actor.x) * 1.9, -420), 420))
        } else {
            actor.squashV += 4
        }
    }

    private func face(_ actor: Actor, _ dt: CGFloat, excited: Bool) {
        let seconds = Double(dt), look = actor.look
        if actor.pokeLeft > 0 { actor.pokeLeft -= seconds; if actor.pokeLeft <= 0 { actor.pokes = 0 } }
        actor.moodLeft -= seconds
        actor.speechLeft -= seconds
        if actor.moodLeft <= 0 { actor.mood = nil }
        actor.pose.mouth = actor.mood ?? (excited && look.restingMouth != .smirk ? .open : look.restingMouth)
        actor.blink -= seconds
        if actor.blink < -0.13 { actor.blink = .random(in: 1.8...5) }
        let lid: CGFloat = switch actor.pose.mouth {
        case _ where actor.blink < 0: 1
        case .oh, .open: look.restingLid * 0.4
        case .grump: 0.55
        default: look.restingLid
        }
        actor.pose.lid += (lid - actor.pose.lid) * min(1, dt * 30)
        let eyes = CGPoint(x: actor.x, y: actor.y - actor.height * 0.65)
        let target = focusLeft > 0 ? focus ?? eyes : CGPoint(x: actor.x + CGFloat(sin(clock * 0.7 + look.pitch)) * 80, y: eyes.y + 10)
        let dx = target.x - eyes.x, dy = target.y - eyes.y, distance = max(1, hypot(dx, dy)), reach = min(1, distance / 60)
        actor.pose.gaze.x += (dx / distance * reach - actor.pose.gaze.x) * min(1, dt * 18)
        actor.pose.gaze.y += (dy / distance * reach - actor.pose.gaze.y) * min(1, dt * 18)
    }

    // MARK: Drawing

    /// `images` returns the loaded photo for a piece of lore, if there is one yet.
    func draw(in base: GraphicsContext, bounds: CGRect, images: (String) -> UIImage?) {
        var room = base
        if shake > 0 { room.translateBy(x: .random(in: -shake...shake), y: .random(in: -shake...shake)) }
        DenDrawing.room(in: room, bounds: bounds)
        DenDrawing.door(swing: doorSwing, in: room)
        for plank in planks {
            var context = room
            context.translateBy(x: plank.at.x, y: plank.at.y)
            context.rotate(by: .degrees(plank.angle))
            DenDrawing.plank(in: context)
        }
        for photo in photos where photo.place == .wall { draw(photo, in: room, images: images) }
        for thing in things where thing.kind == .bust { draw(thing, in: room) }
        DenDrawing.couch(dip: couchDip, in: room)
        for thing in things where thing.kind != .bust { draw(thing, in: room) }
        for actor in actors { drawShadow(actor, in: room) }
        for actor in actors { draw(actor, in: room) }
        for photo in photos { if case .held = photo.place { draw(photo, in: room, images: images) } }
        for photo in photos where photo.place == .hand { draw(photo, in: base, images: images) }
        for photo in photos where photo.place == .dragged || photo.place == .flying { draw(photo, in: base, images: images) }
        for bit in bits {
            let fade = 1 - bit.age / bit.life, r = bit.r * (0.4 + 0.6 * fade)
            base.fill(Path(ellipseIn: CGRect(x: bit.at.x - r, y: bit.at.y - r, width: r * 2, height: r * 2)), with: .color(bit.color.opacity(fade)))
        }
        drawBar(in: base)
        for spark in sparks where spark.age > 0 {
            let dot = CGRect(x: spark.at.x - 9, y: spark.at.y - 9, width: 18, height: 18)
            base.fill(Path(ellipseIn: dot), with: .color(.white))
            base.fill(Path(ellipseIn: dot.insetBy(dx: 2, dy: 2)), with: .color(DenPalette.lime))
        }
        for actor in actors where actor.speechLeft > 0 {
            let raised: CGFloat = photos.contains { $0.place == .held(actor.id) } ? 108 : 26 * actor.scale + 14
            DenDrawing.label(actor.speech, at: CGPoint(x: actor.x, y: max(barY + 50, actor.y - actor.height - raised)), size: 15, limits: 8...382, opacity: min(1, actor.speechLeft * 5), in: base)
        }
    }

    private func drawBar(in base: GraphicsContext) {
        var context = base
        context.translateBy(x: 195, y: barY)
        context.scaleBy(x: 1 + barPop * 0.02, y: 1 + barPop * 0.2)
        context.fill(Path(roundedRect: CGRect(x: -177, y: -12, width: 354, height: 24), cornerRadius: 12), with: .color(Color(denHex: 0x7FAE97)))
        context.fill(Path(roundedRect: CGRect(x: -173, y: -8, width: max(16, barEnd - 22), height: 16), cornerRadius: 8), with: .color(DenPalette.lime))
    }

    private func draw(_ photo: Photo, in base: GraphicsContext, images: (String) -> UIImage?) {
        var context = base
        context.translateBy(x: photo.at.x, y: photo.at.y)
        if photo.place == .wall { context.translateBy(x: 0, y: -48) }
        context.rotate(by: .degrees(photo.angle))
        if photo.place == .wall { context.translateBy(x: 0, y: 48) }
        context.scaleBy(x: photo.zoom, y: photo.zoom)
        let image = images(photo.lore.id).map { context.resolve(Image(uiImage: $0)) }
        let isNew: Bool = if case .held = photo.place { true } else { false }
        DenDrawing.photo(image, isNew: isNew, in: context)
    }

    private func draw(_ thing: Thing, in base: GraphicsContext) {
        var context = base
        context.translateBy(x: thing.kind.spot.x, y: thing.y)
        let flat = thing.kind == .splat
        context.scaleBy(x: max(0.05, flat ? 1 + thing.squash : 1 - thing.squash * 0.6), y: max(0.05, 1 + thing.squash))
        DenDrawing.keepsake(thing.kind, in: context)
    }

    private func drawShadow(_ actor: Actor, in context: GraphicsContext) {
        let overCouch = actor.grip == nil && !actor.fallingThrough && actor.y <= Self.seat + 1 && actor.x > 38 && actor.x < 204
        let lift = min(max((actor.floor - actor.y) / 300, 0), 1), strength = overCouch ? 0.8 : 1 - lift * 0.5
        DenDrawing.shadow(x: actor.x, y: overCouch ? Self.seat + 3 + couchDip : actor.floor + 4, width: actor.width * strength, strength: strength, in: context)
    }

    private func draw(_ actor: Actor, in base: GraphicsContext) {
        var context = base
        let breath = calm ? 0 : CGFloat(sin(clock * 2.4 + actor.look.pitch)) * 0.013
        let tall = max(0.4, 1 + actor.squash + breath)
        context.translateBy(x: actor.x, y: actor.y)
        context.rotate(by: .degrees(actor.lean))
        if actor.spin > 0 {
            context.translateBy(x: 0, y: -actor.height / 2)
            context.rotate(by: .degrees(actor.spin))
            context.translateBy(x: 0, y: actor.height / 2)
        }
        context.scaleBy(x: actor.scale / sqrt(tall), y: actor.scale * tall)
        DenDrawing.alien(actor.look, pose: actor.pose, in: context)
        if !actor.airborne, actor.grip == nil, !actor.seated {
            var name = base
            name.opacity = 0.9
            name.draw(Text(actor.handle).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(DenDrawing.ink), at: CGPoint(x: actor.x, y: actor.floor + 18))
        }
    }
}
