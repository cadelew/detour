import SwiftUI

/// The forest the clearing sits in, drawn in the den's flat style on a 390×844 stage.
enum ClearingDrawing {
    struct Shape {
        var path: Path
        var color: Color
        init(_ path: Path, _ color: Color) { (self.path, self.color) = (path, color) }
    }

    private static func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ ry: CGFloat? = nil) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - (ry ?? r), width: r * 2, height: (ry ?? r) * 2))
    }

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous)
    }

    private static func color(_ value: UInt32) -> Color { Color(denHex: value) }
    private static func hex(_ value: UInt32) -> GraphicsContext.Shading { .color(Color(denHex: value)) }
    private static func line(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    private static let shadow = DenPalette.ink.opacity(0.19)

    // MARK: Scenery

    /// Trees past both edges too, for phones that show more than the stage is wide.
    private static let trees: (far: [Shape], near: [Shape]) = {
        var seed = 7
        func random() -> CGFloat {
            seed = seed * 16807 % 2_147_483_647
            return CGFloat(seed - 1) / 2_147_483_646
        }
        func tree(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tone: UInt32, _ k: CGFloat) -> [Shape] {
            [Shape(box(x - 6, y - 30, 12, 48, 4), color(0x8A6250)),
             Shape(dot(x, y - r * 1.25 * k, r, r * 1.25 * k), color(tone)),
             Shape(dot(x - r * 0.3, y - r * 1.55 * k, r * 0.34, r * 0.4), .white.opacity(0.12))]
        }
        func far(_ i: Int) -> [Shape] {
            let x = CGFloat(i) * 40 - 8 + random() * 12, y = 292 + random() * 14
            return tree(x, y, 34 + random() * 12, 0x78AE83, 0.9)
        }
        func near(_ i: Int) -> [Shape] {
            let x = CGFloat(i) * 68 - 14 + random() * 16, y = 332 + random() * 8
            return tree(x, y, 42 + random() * 12, 0x5E9A62, 1.15)
        }
        let backRow = (0..<11).flatMap(far), frontRow = (0..<7).flatMap(near)
        return (backRow + [-3, -2, -1, 11, 12, 13].flatMap(far), frontRow + [-2, -1, 7, 8].flatMap(near))
    }()

    private static let hills = [Shape(dot(90, 330, 230, 90), color(0x94C3A0)), Shape(dot(330, 330, 200, 105), color(0x8ABB97))]

    private static let flowers: [Shape] = {
        let spots: [(CGFloat, CGFloat, UInt32)] = [(40, 560, 0xFFFFFF), (120, 742, 0xF6C3DA), (352, 590, 0xF6C3DA), (205, 452, 0xFFFFFF),
                                                   (268, 742, 0xFFFFFF), (24, 712, 0xF6D98C), (366, 482, 0xF6D98C), (166, 548, 0xF6D98C), (282, 618, 0xFFFFFF)]
        return spots.flatMap { x, y, tone in
            var petals = Path()
            for i in 0..<5 {
                let angle = CGFloat(i) * 1.257
                petals.addPath(dot(x + cos(angle) * 4, y + sin(angle) * 4, 3))
            }
            return [Shape(petals, color(tone)), Shape(dot(x, y, 2.4), color(0xE9B553))]
        }
    }()

    private static let clouds: [(x: CGFloat, y: CGFloat, puffs: Path)] = [(80, 140, 1), (250, 205, 0.7)].map { x, y, w in
        var puffs = dot(x, y, 34 * w, 13 * w)
        puffs.addPath(dot(x + 18 * w, y - 9 * w, 19 * w, 14 * w))
        return (x, y, puffs)
    }

    private static let sun = dot(312, 150, 30)
    private static let lawn = dot(195, 592, 215, 166)

    private static func fill(_ shapes: [Shape], in context: GraphicsContext) {
        for shape in shapes { context.fill(shape.path, with: .color(shape.color)) }
    }

    /// `bounds` is the whole screen in stage points, which can reach past the stage on every side.
    static func scenery(in context: GraphicsContext, bounds: CGRect, time: Double, calm: Bool) {
        let left = bounds.minX - 30, width = bounds.width + 60
        context.fill(Path(CGRect(x: left, y: bounds.minY - 30, width: width, height: bounds.height + 60)), with: hex(0xB4D5EC))
        context.fill(sun, with: hex(0xF6D98C))
        for cloud in clouds {
            var drifting = context
            if !calm { drifting.translateBy(x: CGFloat(sin(time * 0.12 + Double(cloud.x))) * 14, y: 0) }
            drifting.fill(cloud.puffs, with: .color(.white.opacity(0.72)))
        }
        fill(hills, in: context)
        fill(trees.far, in: context)
        context.fill(Path(CGRect(x: left, y: 312, width: width, height: bounds.maxY - 282)), with: hex(0x9CC680))
        fill(trees.near, in: context)
        context.fill(box(left, 344, width, max(520, bounds.maxY - 314), 90), with: hex(0xA9CF8C))
        context.fill(lawn, with: hex(0xBFDE9C))
        fill(flowers, in: context)
    }

    private static let bushes: [(left: Bool, x: CGFloat, path: Path, color: Color)] = [
        (true, -4, dot(0, 790, 60, 52), color(0x5E9A62)), (false, 4, dot(0, 800, 64, 58), color(0x5E9A62)),
        (true, 56, dot(0, 806, 44, 36), color(0x78AE83)), (false, -50, dot(0, 812, 40, 34), color(0x78AE83)),
    ]

    /// The shrubs in front of everyone, tucked into the screen's corners.
    static func foreground(in context: GraphicsContext, bounds: CGRect) {
        let edge = (left: min(0, bounds.minX), right: max(ClearingStage.size.width, bounds.maxX))
        for bush in bushes {
            var corner = context
            corner.translateBy(x: (bush.left ? edge.left : edge.right) + bush.x, y: 0)
            corner.fill(bush.path, with: .color(bush.color))
        }
    }

    // MARK: Pad

    private static let dashes = StrokeStyle(lineWidth: 3, dash: [9, 8])
    private static let padRing = dot(0, 0, 44, 18)
    private static let plus = Path(den: "M-9 0H9M0 -7V7")

    static func pad(at spot: CGPoint, pulse: CGFloat, in base: GraphicsContext) {
        var context = base
        context.translateBy(x: spot.x, y: spot.y)
        context.fill(dot(0, 3, 54 + pulse, 24 + pulse * 0.4), with: hex(0x7FA968))
        context.fill(dot(0, 0, 54 + pulse, 24 + pulse * 0.4), with: hex(0xF6EFE0))
        context.stroke(padRing, with: .color(Theme.plum), style: dashes)
        context.stroke(plus, with: .color(Theme.plum), style: line(5))
    }

    // MARK: Ships

    /// Hull and trim, picked by the crew's id.
    private static let hulls: [(Color, Color)] = [
        (color(0xF7A596), color(0xDD7F6E)), (color(0x7D62A3), color(0x5D4A7D)), (color(0xF0C56E), color(0xD9A443)),
        (color(0x6CCBB8), color(0x4FB09D)), (color(0x7FB0E6), color(0x6797D3)),
    ]
    private static let legs = Path(den: "M-34 -14L-46 2M34 -14L46 2")
    private static let fins = Path(den: "M-30 -34Q-54 -24 -50 2L-26 -6ZM30 -34Q54 -24 50 2L26 -6Z")
    private static let rocket = Path(den: "M0 -122C34 -98 40 -40 30 2H-30C-40 -40 -34 -98 0 -122Z")
    private static let nose = Path(den: "M0 -122C14 -112 22 -98 27 -84H-27C-22 -98 -14 -112 0 -122Z")
    private static let aerial = Path(den: "M-18 -70Q-20 -88 -28 -92")
    private static let door = Path { path in
        path.move(to: CGPoint(x: -13, y: 2))
        path.addLine(to: CGPoint(x: -13, y: -22))
        path.addArc(center: CGPoint(x: 0, y: -22), radius: 13, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: 13, y: 2))
        path.closeSubpath()
    }
    private static let spill = Path(den: "M-13 2H13L26 22H-26Z")
    private static let pole = Path(den: "M30 -68V-112")

    /// `open` runs from 0, shut, to 1.
    static func ship(shape: Int, tint: Int, lights: Bool, flag: Bool, open: CGFloat, time: Double, calm: Bool, in context: GraphicsContext) {
        let (hull, trim) = hulls[tint % hulls.count]
        context.fill(dot(0, 3, 56, 9), with: .color(DenPalette.ink.opacity(0.15)))
        switch shape {
        case 0:
            context.stroke(legs, with: .color(trim), style: line(9))
            context.fill(dot(0, -70, 27), with: hex(0xC9E1F7))
            context.fill(dot(-9, -79, 6, 8), with: .color(.white.opacity(0.69)))
            context.fill(box(-27, -50, 54, 52, 10), with: .color(hull))
            context.fill(dot(0, -46, 58, 19), with: .color(trim))
            context.fill(dot(0, -51, 58, 17), with: .color(hull))
        case 1:
            context.fill(fins, with: .color(trim))
            context.fill(rocket, with: .color(hull))
            context.fill(nose, with: hex(0xF7A596))
            context.fill(dot(0, -64, 13), with: hex(0xF6EFE0))
            context.fill(dot(0, -64, 9), with: hex(0xC9E1F7))
        default:
            context.fill(box(-50, -70, 100, 72, 30), with: .color(hull))
            context.fill(Path(roundedRect: CGRect(x: -50, y: -24, width: 100, height: 26),
                              cornerRadii: RectangleCornerRadii(topLeading: 4, bottomLeading: 18, bottomTrailing: 18, topTrailing: 4)), with: .color(trim))
            for x in [CGFloat(-33), 33] {
                context.fill(dot(x, -44, 10), with: hex(0xF6EFE0))
                context.fill(dot(x, -44, 7), with: hex(0xC9E1F7))
            }
            context.stroke(aerial, with: .color(trim), style: line(4))
            context.fill(dot(-29, -93, 5), with: hex(0xF58A78))
        }
        context.fill(door, with: open > 0.02 ? hex(0xFFE08A) : .color(DenPalette.ink))
        if open < 1 {
            var hatch = context
            hatch.clip(to: door)
            hatch.fill(Path(CGRect(x: -14, y: -38 - 38 * open, width: 28, height: 42)), with: hex(shape == 1 ? 0x9378BA : 0xFFF3DC))
            hatch.fill(dot(6, -15 - 38 * open, 2.3), with: .color(DenPalette.ink))
        }
        if open > 0.02 {
            var glow = context
            glow.opacity = open * 0.5
            glow.fill(spill, with: hex(0xFFE08A))
        }
        if lights {
            for i in 0..<5 {
                let on = calm || (Int(time * 3) + i) % 2 == 1
                context.fill(dot(-40 + CGFloat(i) * 20, -50 + cos(CGFloat(i - 2) * 0.7) * 6, 4.5), with: hex(on ? 0xFFF6B8 : 0xC96553))
            }
        }
        if flag {
            let wave = calm ? 0 : CGFloat(sin(time * 4)) * 3
            context.stroke(pole, with: hex(0x5D4A7D), style: line(4))
            var cloth = Path()
            cloth.move(to: CGPoint(x: 32, y: -111))
            cloth.addQuadCurve(to: CGPoint(x: 60, y: -108 + wave), control: CGPoint(x: 44, y: -116 + wave))
            cloth.addLine(to: CGPoint(x: 53, y: -99 + wave))
            cloth.addLine(to: CGPoint(x: 60, y: -89 + wave))
            cloth.addQuadCurve(to: CGPoint(x: 32, y: -91), control: CGPoint(x: 44, y: -96 + wave))
            cloth.closeSubpath()
            context.fill(cloth, with: .color(DenPalette.lime))
        }
    }

    // MARK: Ball, names and naps

    private static let ballShape = dot(0, 0, 11)
    private static let ballStripe = Path { path in
        path.addArc(center: .zero, radius: 11, startAngle: .radians(-0.5), endAngle: .radians(0.5), clockwise: false)
        path.addLine(to: .zero)
        path.addArc(center: .zero, radius: 11, startAngle: .radians(2.6), endAngle: .radians(3.6), clockwise: false)
        path.addLine(to: .zero)
    }

    static func ball(_ ball: ClearingStage.Ball, in context: GraphicsContext) {
        context.fill(dot(ball.x, ball.y + 1, 10, 3.5), with: .color(shadow))
        var spinning = context
        spinning.translateBy(x: ball.x, y: ball.y - 10 - ball.z)
        spinning.rotate(by: .radians(ball.spin))
        spinning.fill(ballShape, with: hex(0xF7A596))
        spinning.fill(ballStripe, with: .color(.white))
    }

    /// A name pill, kept on the stage. Long names are cut short.
    static func label(_ string: String, at point: CGPoint, text: Color = DenPalette.ink, fill: Color = .white.opacity(0.88),
                      clamped: Bool = true, in context: GraphicsContext) {
        let short = string.count > 14 ? string.prefix(13) + "…" : string
        let resolved = context.resolve(Text(short).font(.system(size: 13, weight: .black, design: .rounded)).foregroundColor(text))
        let width = resolved.measure(in: CGSize(width: 300, height: 40)).width
        let x = clamped ? max(width / 2 + 14, min(376 - width / 2, point.x)) : point.x
        context.fill(box(x - width / 2 - 8, point.y - 10, width + 16, 20, 10), with: .color(fill))
        context.draw(resolved, at: CGPoint(x: x, y: point.y + 0.5))
    }

    static func zzz(x: CGFloat, top: CGFloat, time: Double, in context: GraphicsContext) {
        for i in 0..<3 {
            let u = CGFloat((time * 0.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1))
            var letter = context
            letter.opacity = 1 - u
            letter.draw(Text("z").font(.system(size: 10 + u * 9, weight: .black, design: .rounded)).foregroundColor(Theme.plum),
                        at: CGPoint(x: x + 14 + u * 16, y: top + 10 - u * 26))
        }
    }

    static func pageDots(count: Int, offset: CGFloat, in context: GraphicsContext) {
        let first = ClearingStage.size.width / 2 - CGFloat(count - 1) * 7
        for i in 0..<count {
            let current = i == Int(offset.rounded())
            context.fill(dot(first + CGFloat(i) * 14, 448, 4), with: .color(current ? Theme.plum : .white.opacity(0.85)))
        }
    }

    static func groundShadow(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, in context: GraphicsContext) {
        context.fill(dot(x, y, width, height), with: .color(shadow))
    }
}

extension ClearingStage {
    /// `bounds` is the whole screen in stage points.
    func draw(in context: GraphicsContext, bounds: CGRect) {
        if iris < 1 { drawOutside(in: context, bounds: bounds) }
        guard iris > 0 else { return }
        var room = context
        if iris < 1, let index = ships.firstIndex(where: { $0.id == boardingID }) {
            let spot = Self.shipSpots[index % Self.shipsPerPage]
            let center = CGPoint(x: spot.x, y: spot.y - 16)
            let far = hypot(max(center.x - bounds.minX, bounds.maxX - center.x), max(center.y - bounds.minY, bounds.maxY - center.y))
            let radius = iris * iris * far
            room.clip(to: Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)))
        }
        room.fill(Path(bounds.insetBy(dx: -30, dy: -30)), with: .color(DenPalette.sky))
    }

    private func drawOutside(in context: GraphicsContext, bounds: CGRect) {
        ClearingDrawing.scenery(in: context, bounds: bounds, time: time, calm: calm)
        ClearingDrawing.pad(at: padSpot, pulse: alone && !calm ? CGFloat(sin(time * 3)) * 3 : 0, in: context)

        // Pages sit a whole screen apart, so a neighbouring one never peeks in on a wide screen.
        let span = max(Self.size.width, bounds.width)
        func place(_ index: Int) -> CGPoint? {
            let away = CGFloat(index / Self.shipsPerPage) - pageOffset
            guard abs(away) < 1 else { return nil }
            let spot = Self.shipSpots[index % Self.shipsPerPage]
            return CGPoint(x: spot.x + away * span, y: spot.y)
        }
        for (index, ship) in ships.enumerated() {
            guard let spot = place(index) else { continue }
            var parked = context
            parked.translateBy(x: spot.x, y: spot.y)
            ClearingDrawing.ship(shape: ship.shape, tint: ship.tint, lights: ship.lights, flag: ship.flag,
                                 open: hatch(ship.id), time: time, calm: calm, in: parked)
        }
        if pageCount > 1 { ClearingDrawing.pageDots(count: pageCount, offset: pageOffset, in: context) }

        let order = actors.sorted { $0.y < $1.y }
        var ballDrawn = alone
        for actor in order {
            if !ballDrawn, ball.y < actor.y {
                ClearingDrawing.ball(ball, in: context)
                ballDrawn = true
            }
            draw(actor, in: context)
        }
        if !ballDrawn { ClearingDrawing.ball(ball, in: context) }
        for actor in order where actor.visible > 0.6 && actor.mode != .board {
            let mine = actor.id == meID
            ClearingDrawing.label(actor.name, at: CGPoint(x: actor.x, y: actor.y + 13), text: mine ? .white : DenPalette.ink,
                                  fill: mine ? Theme.plum : .white.opacity(0.88), in: context)
            if actor.sayLeft > 0 {
                let top = actor.y - actor.z - (actor.look.height + 30) * actor.scale
                ClearingDrawing.label(actor.say, at: CGPoint(x: actor.x, y: top - 4), fill: .white, in: context)
            }
        }
        if phase == .out || phase == .returning {
            for (index, ship) in ships.enumerated() {
                guard let spot = place(index) else { continue }
                ClearingDrawing.label(ship.name, at: CGPoint(x: spot.x, y: spot.y + 19), text: Theme.plum, fill: .white,
                                      clamped: false, in: context)
            }
        }
        ClearingDrawing.foreground(in: context, bounds: bounds)
    }

    private func draw(_ actor: Actor, in base: GraphicsContext) {
        guard actor.visible > 0 else { return }
        let look = actor.look
        let scale = actor.scale * actor.visible
        let bob = actor.moving && actor.z == 0 ? abs(sin(actor.walk)) * 4 : 0
        let breath = calm ? 0 : CGFloat(sin(time * 2.2 + Double(actor.name.count))) * 0.015
        ClearingDrawing.groundShadow(x: actor.x, y: actor.y, width: look.width * scale, height: 7 * scale, in: base)

        let napping = actor.nap > 0, up = actor.z > 2, glad = up || actor.happy > 0
        let blink = !calm && sin(time * 0.9 + Double(actor.name.count) * 2) > 0.985
        let pose = AlienPose(
            arm: up ? 95 : actor.moving ? sin(actor.walk) * 16 : actor.happy > 0 ? 70 : 0,
            stride: actor.moving ? sin(actor.walk) * 28 : 0,
            lid: napping || blink ? 1 : look.restingLid,
            mouth: glad ? .open : look.restingMouth,
            gaze: napping ? .zero : CGPoint(x: actor.face, y: 0.15)
        )
        var body = base
        body.translateBy(x: actor.x, y: actor.y - actor.z - bob)
        if actor.moving { body.rotate(by: .radians(sin(actor.walk) * 0.05)) }
        body.scaleBy(x: scale * (1 + actor.squash * 0.6 - breath), y: scale * (1 - actor.squash * 0.7 + breath))
        DenDrawing.alien(look, pose: pose, in: body)

        if napping {
            ClearingDrawing.zzz(x: actor.x, top: actor.y - actor.z - (look.height + 30) * scale, time: time, in: base)
        }
    }
}
