import SwiftUI

enum AlienMouth { case smile, smirk, open, grump, wobble, oh }

struct AlienLook {
    var height: CGFloat
    /// Half the body width.
    var width: CGFloat
    var color: Color
    var shade: Color
    var body: Path
    var restingLid: CGFloat = 0
    var restingMouth: AlienMouth
    var mouthY: CGFloat
    var shoulder: CGPoint
    var hip: CGFloat
    var cheek: CGPoint
    var eyes: [(center: CGPoint, radius: CGFloat)]
    var pitch: Double
    var speed: CGFloat
    var lines: [String]
    var fedUp: String
    var flying: String
    /// Where a hat's brim sits on the head, how wide it is and how it leans.
    var brim: (y: CGFloat, width: CGFloat, tilt: Double)
    /// The middle of the neckwear band, how far out it reaches and how much it curves.
    var collar: (y: CGFloat, half: CGFloat, sag: CGFloat)
    var outfit = Outfit.none
}

struct AlienPose {
    var arm: CGFloat = 0
    var wave: CGFloat = 0
    var stride: CGFloat = 0
    var lid: CGFloat = 0
    var mouth: AlienMouth = .smile
    /// Where the pupils point, each axis from -1 to 1.
    var gaze: CGPoint = .zero
}

extension Alien {
    var look: AlienLook { Self.looks[self]! }

    private static let looks: [Alien: AlienLook] = [
        .sunny: AlienLook(
            height: 112, width: 52, color: Color(denHex: 0xFFCB4D), shade: Color(denHex: 0xEFB02F),
            body: Path(den: "M0 -110C36 -110 54 -82 54 -50C54 -20 36 -9 0 -9C-36 -9 -54 -20 -54 -50C-54 -82 -36 -110 0 -110Z"),
            restingMouth: .smile, mouthY: -40, shoulder: CGPoint(x: 45, y: -46), hip: 21, cheek: CGPoint(x: 40, y: -47),
            eyes: [(CGPoint(x: -19, y: -72), 16), (CGPoint(x: 19, y: -74), 21)], pitch: 330, speed: 1.25,
            lines: ["hehe", "again!", "AGAIN", "hehehehe", "ok my tooth hurts"], fedUp: "too much hehe", flying: "WHEEEE",
            brim: (-99, 60, -6), collar: (-15, 43, 7)),
        .oneEye: AlienLook(
            height: 96, width: 56, color: Color(denHex: 0xF58A78), shade: Color(denHex: 0xE07060),
            body: Path(den: "M0 -94C38 -94 59 -76 59 -49C59 -22 38 -9 0 -9C-38 -9 -59 -22 -59 -49C-59 -76 -38 -94 0 -94Z"),
            restingMouth: .wobble, mouthY: -27, shoulder: CGPoint(x: 49, y: -46), hip: 24, cheek: CGPoint(x: 41, y: -38),
            eyes: [(CGPoint(x: 0, y: -62), 25)], pitch: 440, speed: 1.05,
            lines: ["eep", "not the eye!", "who did that", "it was you", "I live here!"], fedUp: "I need a minute.", flying: "NOPE NOPE NOPE",
            brim: (-89, 56, -5), collar: (-7, 46, 11)),
        .noodle: AlienLook(
            height: 150, width: 34, color: Color(denHex: 0x7FB0E6), shade: Color(denHex: 0x6797D3),
            body: Path(den: "M0 -148C24 -148 31 -128 31 -106C31 -88 36 -68 36 -46C36 -20 24 -9 0 -9C-24 -9 -36 -20 -36 -46C-36 -68 -31 -88 -31 -106C-31 -128 -24 -148 0 -148Z"),
            restingLid: 0.45, restingMouth: .smirk, mouthY: -80, shoulder: CGPoint(x: 25, y: -62), hip: 14, cheek: CGPoint(x: 21, y: -86),
            eyes: [(CGPoint(x: -13, y: -106), 12), (CGPoint(x: 14, y: -106), 12)], pitch: 190, speed: 0.8,
            lines: ["No.", "I felt that.", "Rude.", "I'm telling the couch.", "Fine. One more."], fedUp: "I'll remember this.", flying: "I allowed this.",
            brim: (-135, 49, 5), collar: (-51, 34, 5)),
    ]
}

extension Path {
    /// Reads the absolute M, L, H, V, C, Q and Z commands the den artwork is written in.
    init(den source: String) {
        self.init()
        let scanner = Scanner(string: source)
        scanner.charactersToBeSkipped = .whitespaces
        var command: Character = "M"
        var at = CGPoint.zero
        func number() -> CGFloat { CGFloat(scanner.scanDouble() ?? 0) }
        func point() -> CGPoint { let x = number(); return CGPoint(x: x, y: number()) }
        while !scanner.isAtEnd {
            if let next = scanner.scanCharacters(from: .uppercaseLetters)?.last { command = next }
            switch command {
            case "M": at = point(); move(to: at)
            case "L": at = point(); addLine(to: at)
            case "H": at.x = number(); addLine(to: at)
            case "V": at.y = number(); addLine(to: at)
            case "Q": let c = point(); at = point(); addQuadCurve(to: at, control: c)
            case "C": let a = point(), b = point(); at = point(); addCurve(to: at, control1: a, control2: b)
            case "Z": closeSubpath()
            default: assertionFailure("Unsupported path command \(command)"); return
            }
        }
    }
}

/// Everything in the den is drawn here, in one flat style, on a 390×844 stage.
enum DenDrawing {
    static let ink = DenPalette.ink

    static func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ ry: CGFloat? = nil) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - (ry ?? r), width: r * 2, height: (ry ?? r) * 2))
    }

    static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous)
    }

    static func line(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
    static func hex(_ value: UInt32) -> GraphicsContext.Shading { .color(Color(denHex: value)) }

    // MARK: Aliens

    private static let horns = Path(den: "M-42 -84Q-56 -108 -46 -124Q-34 -112 -20 -102ZM42 -84Q56 -108 46 -124Q34 -112 20 -102Z")
    private static let tuft = Path(den: "M-10 -104Q-8 -118 -2 -108Q2 -124 6 -108Q14 -116 12 -103Z")
    private static let curl = Path(den: "M0 -90C-4 -108 2 -122 16 -122C28 -122 30 -106 19 -106C13 -106 13 -113 18 -114")
    private static let antennae = Path(den: "M-12 -140Q-14 -158 -24 -164M12 -140Q14 -158 24 -164")
    private static let smile = Path(den: "M-15 -2Q0 13 15 -2")
    private static let smirk = Path(den: "M-9 1Q3 9 12 -3")
    private static let grump = Path(den: "M-12 5Q0 -6 12 5")
    private static let wobble = Path(den: "M-20 0Q-15 -7 -10 0Q-5 7 0 0Q5 -7 10 0Q15 7 20 0")
    private static let openMouth = Path(den: "M-17 -5Q0 -8 17 -5Q15 17 0 17Q-15 17 -17 -5Z")

    private static let antennaeEnds = Path(den: "M-17 -153Q-19 -160 -24 -164M17 -153Q19 -160 24 -164")

    private static func antennaeTips(_ look: AlienLook, through: Bool, in context: GraphicsContext) {
        if through { context.stroke(antennaeEnds, with: .color(look.shade), style: line(5)) }
        context.fill(dot(-25, -166, 7), with: hex(0xF0C56E))
        context.fill(dot(25, -166, 7), with: hex(0xF0C56E))
    }

    static func alien(_ look: AlienLook, pose: AlienPose, in context: GraphicsContext) {
        for side in [CGFloat(-1), 1] {
            var arm = context
            arm.translateBy(x: side * look.shoulder.x, y: look.shoulder.y)
            arm.rotate(by: .degrees(-side * (12 + pose.arm) + pose.wave))
            arm.stroke(Path(den: "M0 0V25"), with: .color(look.shade), style: line(13))
            var leg = context
            leg.translateBy(x: side * look.hip, y: -11)
            leg.rotate(by: .degrees(side * pose.stride))
            leg.stroke(Path(den: "M0 0V7"), with: .color(look.shade), style: line(15))
        }
        // A flower sits to one side; every other hat covers the tuft or curl.
        let coversTop = look.outfit.hat != nil && look.outfit.hat != .flower
        let tooth: Bool
        switch look.restingMouth {
        case .smile:
            context.fill(horns, with: hex(0xF6EFE0))
            if !coversTop { context.fill(tuft, with: .color(look.color)) }
            tooth = true
        case .smirk:
            context.stroke(antennae, with: .color(look.shade), style: line(5))
            antennaeTips(look, through: false, in: context)
            tooth = false
        default:
            if !coversTop { context.stroke(curl, with: .color(look.shade), style: line(7)) }
            tooth = false
        }
        context.fill(look.body, with: .color(look.color))
        for side in [CGFloat(-1), 1] {
            context.fill(dot(side * look.cheek.x, look.cheek.y, 8, 5), with: .color(Color(denHex: 0xEF6A5A).opacity(0.45)))
        }
        for (center, r) in look.eyes {
            var eye = context
            eye.clip(to: dot(center.x, center.y, r))
            eye.fill(dot(center.x, center.y, r), with: .color(.white))
            eye.fill(dot(center.x + pose.gaze.x * r * 0.42, center.y + pose.gaze.y * r * 0.42, r * 0.5), with: .color(ink))
            if pose.lid > 0.01 {
                eye.fill(box(center.x - r - 1, center.y - r - 1, r * 2 + 2, (r * 2 + 2) * pose.lid), with: .color(look.shade))
            }
        }
        // Neckwear goes on before the mouth, so it can never cover it.
        if let neck = look.outfit.neck { neckwear(neck, collar: look.collar, in: context) }
        var mouth = context
        mouth.translateBy(x: 0, y: look.mouthY)
        switch pose.mouth {
        case .smile: mouth.stroke(smile, with: .color(ink), style: line(5))
        case .smirk: mouth.stroke(smirk, with: .color(ink), style: line(5))
        case .grump: mouth.stroke(grump, with: .color(ink), style: line(5))
        case .wobble: mouth.stroke(wobble, with: .color(ink), style: line(5))
        case .oh: mouth.fill(dot(0, 3, 7, 9), with: .color(ink))
        case .open:
            mouth.fill(openMouth, with: .color(ink))
            mouth.fill(dot(0, 12, 8, 4), with: hex(0xF58A78))
        }
        if tooth, pose.mouth == .smile || pose.mouth == .open {
            mouth.fill(box(-7, pose.mouth == .open ? -7 : 3, 9, 10, 2), with: .color(.white))
        }
        if let glasses = look.outfit.glasses { self.glasses(glasses, eyes: look.eyes, edge: look.width * 0.93, in: context) }
        if let worn = look.outfit.hat {
            var top = context
            top.translateBy(x: 0, y: look.brim.y)
            top.rotate(by: .degrees(look.brim.tilt))
            top.scaleBy(x: look.brim.width / 60, y: look.brim.width / 60)
            hat(worn, in: top)
            // Antennae poke through soft hats, and stand behind the rest.
            if look.restingMouth == .smirk { antennaeTips(look, through: worn == .beanie || worn == .cap, in: context) }
        }
    }

    // MARK: Room

    static func room(in context: GraphicsContext, bounds: CGRect, rug: Bool = true) {
        let left = bounds.minX - 30, width = bounds.width + 60
        context.fill(box(left, bounds.minY - 30, width, 640 - bounds.minY), with: hex(0xA8D0BB))
        context.fill(box(left, 470, width, 130), with: hex(0x98C4AD))
        context.fill(box(left, 582, width, 18), with: hex(0xF3E3C4))
        context.fill(box(left, 598, width, bounds.maxY - 598 + 30), with: hex(0xDC9A68))
        for y in [CGFloat(650), 720, 795] { context.fill(box(left, y - 2, width, 4), with: hex(0xCD8856)) }
        guard rug else { return }
        context.fill(dot(195, 690, 176, 44), with: hex(0xF0C56E))
        context.fill(dot(195, 690, 126, 29), with: hex(0xE9B553))
    }

    private static func arch(_ half: CGFloat, _ height: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -half, y: 0))
            path.addLine(to: CGPoint(x: -half, y: -height))
            path.addArc(center: CGPoint(x: 0, y: -height), radius: half, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: half, y: 0))
            path.closeSubpath()
        }
    }

    /// `swing` runs from 0, shut, to 1, open.
    static func door(swing: CGFloat, in base: GraphicsContext) {
        var context = base
        context.translateBy(x: 330, y: 592)
        context.fill(arch(48, 150), with: hex(0x5D4A7D))
        context.fill(arch(38, 148), with: hex(0xFFE08A))
        context.fill(box(-30, -104, 34, 100, 6), with: hex(0x8FC7E8))
        context.fill(box(-30, -68, 34, 4), with: hex(0x6DAED4))
        context.stroke(Path(den: "M-22 -90V-78M-22 -56V-38"), with: .color(.white), style: line(5))
        context.fill(box(8, -46, 28, 42, 5), with: hex(0xEE7F68))
        context.fill(box(11, -64, 22, 18, 5), with: hex(0x5D4A7D))
        context.stroke(Path(den: "M8 -64H36"), with: hex(0x5D4A7D), style: line(6))
        context.translateBy(x: 38 * swing, y: 0)
        context.scaleBy(x: 1 - swing * 0.9, y: 1)
        context.fill(arch(38, 148), with: hex(0xB96F52))
        context.stroke(Path(den: "M-13 -4V-180M13 -4V-180"), with: hex(0xA65F45), lineWidth: 4)
        context.fill(dot(-26, -74, 5), with: hex(0xFFE08A))
    }

    static func plank(in context: GraphicsContext) {
        context.fill(box(-56, -10, 112, 20, 6), with: hex(0xE6B27D))
        context.fill(dot(-44, 0, 3.5), with: hex(0x9C6B45))
        context.fill(dot(44, 0, 3.5), with: hex(0x9C6B45))
    }

    static func couch(dip: CGFloat, in context: GraphicsContext) {
        context.fill(box(28, 600, 16, 20, 6), with: hex(0x4B3A68))
        context.fill(box(196, 600, 16, 20, 6), with: hex(0x4B3A68))
        context.fill(box(26, 476, 188, 124, 34), with: hex(0x7D62A3))
        context.fill(box(118, 480, 4, 62), with: hex(0x6F5594))
        context.fill(box(34, 544 + dip, 172, 36, 16), with: hex(0x9378BA))
        context.fill(box(118, 548 + dip, 4, 28), with: hex(0x7D62A3))
        context.fill(box(30, 572, 180, 36, 12), with: hex(0x6F5594))
        context.fill(box(8, 526, 38, 84, 18), with: hex(0x8A6FB2))
        context.fill(box(194, 526, 38, 84, 18), with: hex(0x8A6FB2))
        context.stroke(Path(den: "M60 504H56M60 514H56M88 504H92M88 514H92M68 496V492M80 496V492M68 522V526M80 522V526"), with: hex(0xF6EFE0), style: line(3))
        context.fill(box(60, 496, 28, 26, 4), with: hex(0xF0C56E))
    }

    static func shadow(x: CGFloat, y: CGFloat, width: CGFloat, strength: CGFloat, in context: GraphicsContext) {
        context.fill(dot(x, y, width, 7 * strength), with: .color(ink.opacity(0.2 * strength)))
    }

    // MARK: Things quests leave behind. The origin is where each one touches down.

    static func keepsake(_ keepsake: Keepsake, in context: GraphicsContext) {
        switch keepsake {
        case .croissant:
            context.fill(Path(den: "M-46 0C-54 -34 -24 -62 6 -58C36 -54 52 -30 46 -4C44 6 30 4 28 -6C24 -22 10 -28 -4 -24C-18 -20 -22 -12 -24 -2C-26 8 -44 10 -46 0Z"), with: hex(0xE39A45))
            context.stroke(Path(den: "M-32 -38L-18 -18M-8 -57L-5 -26M20 -54L14 -23M41 -34L27 -10"), with: hex(0xC97C2C), style: line(5))
        case .cone:
            context.fill(box(-28, -10, 56, 12, 5), with: hex(0xD9622F))
            context.fill(Path(den: "M-20 -8L-6 -66Q0 -72 6 -66L20 -8Z"), with: hex(0xF47B41))
            context.fill(Path(den: "M-15 -28L-10.5 -46H10.5L15 -28Z"), with: .color(.white))
        case .pigeon:
            context.stroke(Path(den: "M-6 0V-8M6 0V-8"), with: hex(0xEE7F68), style: line(4))
            context.fill(Path(den: "M34 -18C24 -34 6 -32 -2 -34C-4 -50 -26 -52 -28 -36C-30 -14 -14 -6 4 -6C18 -6 28 -10 34 -18Z"), with: hex(0x8C93B8))
            context.fill(Path(den: "M30 -20C18 -32 4 -26 2 -18C8 -10 22 -12 30 -20Z"), with: hex(0x6F76A0))
            context.fill(Path(den: "M-27 -38L-38 -34L-27 -30Z"), with: hex(0xF0C56E))
            context.fill(dot(-19, -39, 5.5), with: .color(.white))
            context.fill(dot(-20, -39, 2.8), with: .color(ink))
        case .splat:
            context.fill(Path(den: "M0 -26C10 -30 14 -18 24 -20C36 -22 34 -8 26 -4C38 4 28 16 18 12V34C18 40.5 8 40.5 8 34V16C4 24 -6 24 -8 14V24C-8 29.5 -16 29.5 -16 24V12C-30 16 -34 2 -24 -4C-36 -12 -24 -24 -14 -18C-12 -26 -6 -24 0 -26Z"), with: hex(0xF27FB2))
            context.fill(dot(-38, -18, 5), with: hex(0xF27FB2))
            context.fill(dot(42, 8, 4), with: hex(0xF27FB2))
        case .bust:
            context.fill(box(-20, -10, 40, 12, 4), with: hex(0xD9D2C3))
            context.fill(Path(den: "M-20 -9C-20 -24 -8 -22 -8 -32H8C8 -22 20 -24 20 -9Z"), with: hex(0xF6EFE0))
            context.fill(dot(0, -46, 16, 19), with: hex(0xF6EFE0))
            context.fill(Path(den: "M-17 -48C-22 -70 20 -74 17 -48C10 -60 -8 -60 -17 -48Z"), with: hex(0xD9D2C3))
            context.fill(box(-15, -52, 13, 9, 4), with: .color(ink))
            context.fill(box(2, -52, 13, 9, 4), with: .color(ink))
            context.stroke(Path(den: "M-4 -49H4M-4 -35H5"), with: .color(ink), style: line(2.5))
        case .ball:
            context.fill(dot(0, -20, 21), with: hex(0xF08A3C))
            var seams = context
            seams.clip(to: dot(0, -20, 21))
            seams.stroke(Path(den: "M0 -42V2M-22 -20H22M-18 -40Q-4 -20 -18 0M18 -40Q4 -20 18 0"), with: hex(0x9C4F22), lineWidth: 3)
        }
    }

    // MARK: Photos and speech

    static func photo(_ image: GraphicsContext.ResolvedImage?, isNew: Bool, in context: GraphicsContext) {
        context.fill(box(-44, -47, 92, 108, 7), with: .color(ink.opacity(0.16)))
        context.fill(box(-46, -52, 92, 108, 7), with: .color(isNew ? DenPalette.lime : .white))
        let frame = CGRect(x: -39, y: -45, width: 78, height: 78)
        var window = context
        window.clip(to: Path(frame))
        window.fill(Path(frame), with: hex(0xDDE7DF))
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        let scale = max(frame.width / image.size.width, frame.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        window.draw(image, in: CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height))
    }

    static func label(_ string: String, at point: CGPoint, size: CGFloat, limits: ClosedRange<CGFloat>, opacity: Double = 1, in base: GraphicsContext) {
        var context = base
        context.opacity = opacity
        let text = context.resolve(Text(string).font(.system(size: size, weight: .bold, design: .rounded)).foregroundColor(ink))
        let measured = text.measure(in: CGSize(width: 300, height: 60))
        let width = measured.width + size * 1.4, height = measured.height + size * 0.5
        let x = min(max(point.x, limits.lowerBound + width / 2), max(limits.upperBound - width / 2, limits.lowerBound + width / 2))
        context.fill(box(x - width / 2, point.y - height / 2, width, height, height / 2), with: .color(.white))
        context.draw(text, at: CGPoint(x: x, y: point.y))
    }
}
