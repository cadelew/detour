import SwiftUI

/// Full-bleed, decorative, ignores hit testing, hidden from accessibility.
struct StoryScenery: View {
    var progress: Double
    var isAnimating: Bool
    var reduceMotion: Bool
    var visitor = Alien.sunny.look

    var body: some View {
        ZStack {
            StoryPalette.sceneColor(progress: progress)
            StoryRoom(lights: visitor.color, passenger: visitor)
                .opacity(welcomeRoomOpacity)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var welcomeRoomOpacity: Double {
        1 - min(max(progress, 0), 1)
    }
}

/// The den, with a ship coming in. The headline sits on its floor.
private struct StoryRoom: View {
    var lights: Color
    var passenger: AlienLook

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 390
            let top = size.height * 0.4 - 598 * scale
            context.translateBy(x: 0, y: top)
            context.scaleBy(x: scale, y: scale)
            DenDrawing.room(in: context, bounds: CGRect(x: 0, y: -top / scale, width: 390, height: size.height / scale), rug: false)
            DenDrawing.couch(dip: 0, in: context)
            DenDrawing.door(swing: 0, in: context)
            // Still in the air. It lands on the next page.
            DenDrawing.shadow(x: 190, y: 664, width: 74, strength: 0.7, in: context)
            var air = context
            air.translateBy(x: 172, y: 588)
            air.rotate(by: .degrees(-14))
            air.scaleBy(x: 0.92, y: 0.92)
            DenDrawing.ship(lights: lights, hatch: 0, passenger: passenger, flying: true, in: air)
        }
    }
}
