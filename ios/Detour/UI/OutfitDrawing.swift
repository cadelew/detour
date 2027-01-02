import SwiftUI

/// Clothes, in the same flat style as the aliens wearing them.
extension DenDrawing {
    // MARK: Hats. Drawn 60 wide on the origin, which is where the brim meets the head.
    // Nothing rises more than 29 above it, so AlienView's headroom always fits.

    static func hat(_ hat: Hat, in context: GraphicsContext) {
        switch hat {
        case .beanie:
            context.fill(Path(den: "M-29 -3C-31 -29 31 -29 29 -3Z"), with: hex(0x3FA79A))
            context.fill(dot(0, -22.5, 6), with: hex(0xF6EFE0))
            context.stroke(dot(0, -22.5, 6), with: hex(0xCDBB95), lineWidth: 2)
            context.fill(box(-31, -10, 62, 12, 6), with: hex(0x2F877C))
            context.stroke(Path(den: "M-20 -7V-2M-10 -7V-1M0 -7V-1M10 -7V-1M20 -7V-2"), with: hex(0x3FA79A), style: line(3))
        case .cap:
            context.fill(Path(den: "M-28 0C-30 -30 28 -30 28 0Z"), with: hex(0x4F7FD0))
            context.fill(dot(0, -23, 4.5, 3.5), with: hex(0x3A62A8))
            context.fill(dot(-1, -11, 6.5), with: hex(0xF6EFE0))
            context.fill(Path(den: "M4 -5C22 -10 44 -7 46 1C46 6 26 4 -2 2Z"), with: hex(0x3A62A8))
        case .flower:
            context.fill(Path(den: "M-14 -4C-6 -16 6 -14 10 -8C2 0 -8 2 -14 -4Z"), with: hex(0x5E9E4B))
            let petals: [(CGFloat, CGFloat)] = [(-21, -20), (-11.5, -13), (-15, -2), (-27, -2), (-30.5, -13)]
            for (x, y) in petals {
                context.fill(dot(x, y, 8.5), with: hex(0xFFFDF8))
                context.stroke(dot(x, y, 8.5), with: hex(0xE58BB4), lineWidth: 2)
            }
            context.fill(dot(-21, -10, 7), with: hex(0xF2A33C))
        case .crown:
            let crown = Path(den: "M-26 0L-29 -23L-13 -13L0 -25L13 -13L29 -23L26 0Z")
            context.fill(crown, with: hex(0xF9CE45))
            context.stroke(crown, with: hex(0xB9791F), style: line(3))
            for (x, y) in [(CGFloat(-29), CGFloat(-23)), (0, -25), (29, -23)] {
                context.fill(dot(x, y, 4), with: hex(0xB9791F))
            }
            context.fill(box(-26, -8, 52, 8, 2), with: hex(0xE0A52E))
            context.fill(dot(0, -4, 4), with: hex(0xC92452))
            context.fill(dot(-15, -4, 3), with: hex(0x4F7FD0))
            context.fill(dot(15, -4, 3), with: hex(0x4F7FD0))
        }
    }

    // MARK: Glasses

    /// Fitted to the eyes, so one eye gets one lens and uneven eyes get uneven ones.
    /// The arms reach out to `edge` on each side.
    static func glasses(_ glasses: Glasses, eyes: [(center: CGPoint, radius: CGFloat)], edge: CGFloat, in context: GraphicsContext) {
        guard let first = eyes.first, let last = eyes.last else { return }
        let frame: Color
        switch glasses {
        case .round: frame = Color(denHex: 0x4B3672)
        case .shades: frame = ink
        case .hearts: frame = Color(denHex: 0xC92452)
        case .stars: frame = Color(denHex: 0xC4620F)
        }
        if glasses == .round, eyes.count == 1 {
            // A lone round lens is a monocle: a cord instead of arms.
            let c = first.center, r = first.radius
            var cord = Path()
            cord.move(to: CGPoint(x: c.x + r * 0.8, y: c.y + r * 0.65))
            cord.addCurve(to: CGPoint(x: edge, y: c.y + r * 0.35), control1: CGPoint(x: c.x + r * 1.15, y: c.y + r * 1.25),
                          control2: CGPoint(x: edge - 4, y: c.y + r * 1.1))
            context.stroke(cord, with: .color(frame), style: line(2.5))
        } else {
            for (side, eye) in [(CGFloat(-1), first), (1, last)] {
                context.stroke(line(from: CGPoint(x: eye.center.x + side * eye.radius, y: eye.center.y - 3),
                                    to: CGPoint(x: side * edge, y: eye.center.y - 7)), with: .color(frame), style: line(4))
            }
        }
        // Lenses that already touch need no bridge.
        if eyes.count > 1, last.center.x - first.center.x > first.radius + last.radius + 4 {
            let from = CGPoint(x: first.center.x + (first.radius + 1) * 0.77, y: first.center.y - (first.radius + 1) * 0.64)
            let to = CGPoint(x: last.center.x - (last.radius + 1) * 0.77, y: last.center.y - (last.radius + 1) * 0.64)
            var bridge = Path()
            bridge.move(to: from)
            bridge.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 4))
            context.stroke(bridge, with: .color(frame), style: line(4))
        }
        // One big eye takes a snugger lens, to stay clear of the mouth.
        let snug: CGFloat = eyes.count > 1 ? 1 : 0.9
        for (center, r) in eyes {
            var lens = context
            lens.translateBy(x: center.x, y: center.y)
            switch glasses {
            case .round:
                let rim = dot(0, 0, r + 1)
                lens.stroke(rim, with: .color(frame), lineWidth: eyes.count > 1 ? 3.5 : 5)
                lens.stroke(Path { $0.addArc(center: .zero, radius: r - 3, startAngle: .degrees(200), endAngle: .degrees(245), clockwise: false) },
                            with: .color(.white), style: line(2.5))
            case .shades:
                let w = r + 2.5
                let shape = Path { path in
                    path.move(to: CGPoint(x: -w, y: -r * 0.72))
                    path.addQuadCurve(to: CGPoint(x: w, y: -r * 0.72), control: CGPoint(x: 0, y: -r * 1.12))
                    path.addCurve(to: CGPoint(x: 0, y: r + 1), control1: CGPoint(x: w, y: r * 0.5), control2: CGPoint(x: w * 0.6, y: r + 1))
                    path.addCurve(to: CGPoint(x: -w, y: -r * 0.72), control1: CGPoint(x: -w * 0.6, y: r + 1), control2: CGPoint(x: -w, y: r * 0.5))
                }
                lens.fill(shape, with: .color(ink))
                lens.stroke(shape, with: .color(ink), style: line(3))
                lens.stroke(line(from: CGPoint(x: -r * 0.55, y: -r * 0.15), to: CGPoint(x: -r * 0.15, y: -r * 0.55)),
                            with: .color(.white.opacity(0.85)), style: line(max(3, r * 0.17)))
            case .hearts:
                let size = r * snug
                lens.scaleBy(x: size, y: size)
                let heart = Path(den: "M0 1.22C-0.5 0.9 -1.34 0.35 -1.3 -0.38C-1.26 -1.2 -0.32 -1.38 0 -0.7C0.32 -1.38 1.26 -1.2 1.3 -0.38C1.34 0.35 0.5 0.9 0 1.22Z")
                lens.fill(heart, with: .color(Color(denHex: 0xF2488B).opacity(0.42)))
                lens.stroke(heart, with: .color(frame), style: line(4 / size))
                lens.stroke(Path(den: "M-0.85 -0.35Q-0.8 -0.7 -0.5 -0.74"), with: .color(.white), style: line(3 / size))
            case .stars:
                let star = star(radius: r * 1.38 * snug, inner: r * 0.82 * snug)
                lens.fill(star, with: .color(Color(denHex: 0xFFB52E).opacity(0.42)))
                lens.stroke(star, with: .color(frame), style: line(3.5))
            }
        }
    }

    private static func line(from: CGPoint, to: CGPoint) -> Path {
        Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }
    }

    private static func star(radius: CGFloat, inner: CGFloat) -> Path {
        Path { path in
            for index in 0..<10 {
                let angle = Double(index) * .pi / 5 - .pi / 2, r = index.isMultiple(of: 2) ? radius : inner
                let point = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }

    // MARK: Neckwear

    /// `collar.y` is the middle of the band, which curves up by `sag` to `half` out on each side.
    static func neckwear(_ item: Neckwear, collar: (y: CGFloat, half: CGFloat, sag: CGFloat), drop: CGFloat? = nil, in context: GraphicsContext) {
        let (y, half, sag) = collar
        let ends = y - sag
        var band = Path()
        band.move(to: CGPoint(x: -half, y: ends))
        band.addQuadCurve(to: CGPoint(x: half, y: ends), control: CGPoint(x: 0, y: y + sag))
        switch item {
        case .scarf:
            var tail = context
            tail.translateBy(x: half * 0.48, y: y - 2)
            tail.rotate(by: .degrees(-9))
            let drop = drop ?? min(26, max(13, -y * 0.9))
            tail.stroke(Path(den: "M-4 \(drop)V\(drop + 4)M1 \(drop)V\(drop + 4)M6 \(drop)V\(drop + 4)"), with: hex(0x4B3672), style: line(3))
            tail.fill(box(-7, 0, 16, drop, 3), with: hex(0x6F4FA8))
            tail.fill(box(-7, drop - 8, 16, 4), with: .color(DenPalette.lime))
            context.stroke(band, with: hex(0x6F4FA8), style: line(11))
            context.stroke(band, with: .color(DenPalette.lime), style: StrokeStyle(lineWidth: 11, dash: [5, 12]))
            context.fill(box(half * 0.48 - 9, y - sag * 0.25 - 8, 17, 15, 6), with: hex(0x5B3F8C))
        case .bow:
            context.stroke(band, with: hex(0xFFFDF8), style: line(4))
            var bow = context
            bow.translateBy(x: 0, y: y)
            let wings = Path(den: "M0 0L-18 -10Q-22 -11 -22 -7V7Q-22 11 -18 10ZM0 0L18 -10Q22 -11 22 -7V7Q22 11 18 10Z")
            bow.fill(wings, with: hex(0xC92452))
            bow.stroke(wings, with: hex(0x8F1638), style: line(2.5))
            bow.fill(box(-5.5, -6.5, 11, 13, 4), with: hex(0x8F1638))
        case .bandana:
            let tip = y + (drop ?? min(22, max(11, -y * 0.75)))
            var cloth = Path()
            cloth.move(to: CGPoint(x: -half, y: ends))
            cloth.addQuadCurve(to: CGPoint(x: half, y: ends), control: CGPoint(x: 0, y: y + sag - 7))
            cloth.addQuadCurve(to: CGPoint(x: 0, y: tip), control: CGPoint(x: half * 0.45, y: y + 5))
            cloth.addQuadCurve(to: CGPoint(x: -half, y: ends), control: CGPoint(x: -half * 0.45, y: y + 5))
            context.fill(cloth, with: hex(0xD93F3F))
            context.stroke(cloth, with: hex(0xA82C33), style: line(3))
            for (x, dy) in [(CGFloat(-0.42), CGFloat(-1)), (-0.14, 3), (0.14, -1), (0.42, 3), (0, 8)] {
                context.fill(dot(x * half, y + dy - abs(x) * sag, 2.2), with: .color(.white))
            }
        case .medal:
            var ribbon = Path()
            ribbon.move(to: CGPoint(x: -half * 0.82, y: ends - 5))
            ribbon.addQuadCurve(to: CGPoint(x: 0, y: y), control: CGPoint(x: -half * 0.4, y: y - 2))
            ribbon.addQuadCurve(to: CGPoint(x: half * 0.82, y: ends - 5), control: CGPoint(x: half * 0.4, y: y - 2))
            context.stroke(ribbon, with: hex(0x3A62A8), style: line(8))
            context.stroke(ribbon, with: hex(0xFFFDF8), style: line(2.5))
            var disc = context
            disc.translateBy(x: 0, y: y + 2)
            disc.fill(dot(0, 0, 10.5), with: hex(0xF9CE45))
            disc.stroke(dot(0, 0, 10.5), with: hex(0xB9791F), lineWidth: 3)
            disc.fill(star(radius: 6.5, inner: 3), with: hex(0xB9791F))
        }
    }

    // MARK: On their own

    /// A wearable by id, centred in `size`. Unknown ids draw nothing.
    static func wearable(_ id: String, in base: GraphicsContext, size: CGSize) {
        var context = base
        func fit(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            let scale = min(size.width / width, size.height / height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -x - width / 2, y: -y - height / 2)
        }
        if let item = Hat(rawValue: id) {
            switch item {
            case .beanie: fit(-34, -33, 68, 38)
            case .cap: fit(-31, -32, 80, 40)
            case .flower: fit(-41, -31, 55, 42)
            case .crown: fit(-35, -31, 70, 35)
            }
            hat(item, in: context)
        } else if let item = Glasses(rawValue: id) {
            fit(-45, -29, 90, 56)
            glasses(item, eyes: [(CGPoint(x: -19, y: 0), 16), (CGPoint(x: 19, y: 0), 16)], edge: 42, in: context)
        } else if let item = Neckwear(rawValue: id) {
            switch item {
            case .scarf: fit(-38, -19, 76, 53)
            case .bow: fit(-26, -18, 52, 36)
            case .bandana: fit(-37, -17, 74, 41)
            case .medal: fit(-31, -20, 62, 44)
            }
            // The bow hides its band here; there is no neck to go round.
            let collar: (CGFloat, CGFloat, CGFloat) = item == .bow ? (0, 0, 0) : (0, 31, 8)
            neckwear(item, collar: collar, drop: 20, in: context)
        }
    }
}
