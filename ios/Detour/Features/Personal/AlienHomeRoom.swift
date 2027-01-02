import SwiftUI

/// Your alien's room, the middle of the home screen.
struct AlienHomeRoom: View {
    var companion: Companion?
    var stage = GrowthStage.tourist
    var height: CGFloat = 360
    var cheering = false
    /// The alien gives a little pop each time this changes.
    var pop = 0
    /// A quick happy hop each time this changes, for something new to wear.
    var outfitReaction = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            Canvas { context, size in
                // A shorter room shrinks the furniture with it, so the window stays in view.
                let fit = min(1, size.height / 360)
                let scale = size.width / 390 * fit
                let left = (size.width - 390 * scale) / 2
                // The rug sits 56 points above the bottom edge of a full-height room.
                let top = size.height - 56 * fit - 690 * scale
                context.translateBy(x: left, y: top)
                context.scaleBy(x: scale, y: scale)
                DenDrawing.room(in: context, bounds: CGRect(x: -left / scale, y: -top / scale, width: size.width / scale, height: size.height / scale))
                DenDrawing.couch(dip: 0, in: context)
                // A window on the wall.
                let frame = Path(roundedRect: CGRect(x: 262, y: 392, width: 96, height: 104), cornerRadius: 40)
                context.fill(frame, with: .color(Color(denHex: 0xC9E1F7)))
                context.stroke(frame, with: .color(.white), lineWidth: 9)
                context.fill(Path(CGRect(x: 307, y: 394, width: 6, height: 100)), with: .color(.white))
                if stage != .tourist {
                    // A Local has a plant.
                    for leaf in [CGRect(x: 318, y: 548, width: 26, height: 54), CGRect(x: 336, y: 562, width: 34, height: 42), CGRect(x: 300, y: 566, width: 32, height: 38)] {
                        context.fill(Path(ellipseIn: leaf), with: .color(Color(denHex: 0x5E9A62)))
                    }
                    context.fill(Path(roundedRect: CGRect(x: 312, y: 594, width: 48, height: 40), cornerRadius: 10), with: .color(Color(denHex: 0xB96F52)))
                }
                if stage == .legend {
                    // A Legend hangs a gold star.
                    var star = Path()
                    for point in 0..<10 {
                        let angle = Double(point) * .pi / 5 - .pi / 2
                        let radius = point.isMultiple(of: 2) ? 34.0 : 15.0
                        let spot = CGPoint(x: 80 + radius * cos(angle), y: 430 + radius * sin(angle))
                        if point == 0 { star.move(to: spot) } else { star.addLine(to: spot) }
                    }
                    star.closeSubpath()
                    context.fill(star, with: .color(Color(denHex: 0xF2C14E)))
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                // Leaves room below for the name.
                PokeableAlien(companion: companion, height: min(210, height - 80), cheering: cheering)
                    .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : pop) { alien, scale in
                        alien.scaleEffect(scale, anchor: .bottom)
                    } keyframes: { _ in
                        CubicKeyframe(1.08, duration: 0.12)
                        SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
                    }
                    .keyframeAnimator(initialValue: CGFloat.zero, trigger: reduceMotion ? 0 : outfitReaction) { alien, lift in
                        alien.offset(y: lift)
                    } keyframes: { _ in
                        CubicKeyframe(-22, duration: 0.16)
                        SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                    }
                if let companion {
                    Text(companion.name)
                        .font(Theme.title(.headline))
                        .foregroundStyle(Theme.plum)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.white, in: Capsule())
                }
            }
            .padding(.bottom, 12)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
    }
}
