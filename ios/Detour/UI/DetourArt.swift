import SwiftUI

/// Who and what stands in for each quest category. People's own photos stay the only photos in the app.
struct CategoryScene: Equatable {
    var wall: Color
    var keepsake: Keepsake
    var alien: Alien

    init(category: String) {
        switch category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "food": (wall, keepsake, alien) = (Theme.sun, .croissant, .noodle)
        case "creative": (wall, keepsake, alien) = (Theme.lavender, .splat, .sunny)
        case "culture": (wall, keepsake, alien) = (Theme.peach, .bust, .noodle)
        case "social": (wall, keepsake, alien) = (Theme.pink, .pigeon, .oneEye)
        case "sports": (wall, keepsake, alien) = (Theme.sky, .ball, .oneEye)
        default: (wall, keepsake, alien) = (Theme.sage, .cone, .sunny)
        }
    }
}

/// A flat drawing for a quest category. Small sizes show only the object.
struct CategoryArt: View {
    var category: String

    var body: some View {
        let scene = CategoryScene(category: category)
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(scene.wall))
            guard size.width > 110 else {
                let scale = min(size.width, size.height) / 104
                context.translateBy(x: size.width / 2, y: size.height * (scene.keepsake == .splat ? 0.48 : 0.76))
                context.scaleBy(x: scale, y: scale)
                DenDrawing.keepsake(scene.keepsake, in: context)
                return
            }
            let floor = size.height * 0.74
            context.fill(Path(CGRect(x: 0, y: floor, width: size.width, height: size.height - floor)), with: .color(Color(denHex: 0xDC9A68)))
            context.fill(Path(CGRect(x: 0, y: floor - 7, width: size.width, height: 9)), with: .color(Color(denHex: 0xF3E3C4)))

            let feet = size.height * 0.9
            let scale = min(size.height / 205, size.width / 215)
            var thing = context
            let onWall = scene.keepsake == .splat
            // Portrait frames have no room for a big one beside the alien.
            let thingScale = scale * (size.width > size.height * 1.3 ? 1.8 : 1)
            thing.translateBy(x: size.width * 0.27, y: onWall ? size.height * 0.36 : feet)
            thing.scaleBy(x: thingScale, y: thingScale)
            if !onWall { DenDrawing.shadow(x: 0, y: 2, width: 40, strength: 1, in: thing) }
            DenDrawing.keepsake(scene.keepsake, in: thing)

            var friend = context
            friend.translateBy(x: size.width * 0.7, y: feet)
            friend.scaleBy(x: scale, y: scale)
            let look = scene.alien.look
            DenDrawing.shadow(x: 0, y: 0, width: look.width, strength: 1, in: friend)
            DenDrawing.alien(look, pose: AlienPose(lid: look.restingLid, mouth: look.restingMouth, gaze: CGPoint(x: -0.8, y: 0.2)), in: friend)
        }
        .accessibilityHidden(true)
    }
}

/// The person's own photo when there is one, otherwise the category drawing.
struct MemoryPicture: View {
    var category: String
    var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    CategoryArt(category: category)
                }
            }
            .clipped()
    }
}

/// A picture hung on the wall, with room for a line underneath.
struct HungPicture<Caption: View>: View {
    var category: String
    var image: UIImage?
    var height: CGFloat
    var tilt: Double = 0
    @ViewBuilder var caption: Caption

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MemoryPicture(category: category, image: image)
                .frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            caption
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .rotationEffect(.degrees(tilt))
    }
}

/// Leaves the label alone. `.plain` fades it while a finger is down, which made aliens see-through.
private struct SolidButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// An alien outside the den. Poke it.
struct PokeableAlien: View {
    var alien: Alien
    var coat = AlienCoat.original
    var outfit = Outfit.none
    var name = "An alien"
    var height: CGFloat = 96
    /// Arms up, eyes wide.
    var cheering = false

    /// Space above the body for horns, curls and antennae.
    private static let headroom: CGFloat = 46

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pokes = 0
    @State private var squashed = false
    @State private var talking = false
    @State private var sound = DenSound()

    var body: some View {
        let look = alien.look(coat, outfit: outfit)
        let width = height * (look.width * 2 + 24) / (look.height + Self.headroom)
        Button(action: poke) {
            Canvas { context, size in
                let scale = size.height / (look.height + Self.headroom)
                context.translateBy(x: size.width / 2, y: size.height - 4 * scale)
                context.scaleBy(x: scale, y: scale)
                let pose = cheering && !talking
                    ? AlienPose(arm: 125, mouth: .open, gaze: CGPoint(x: 0, y: -0.4))
                    : talking
                    ? AlienPose(mouth: .open, gaze: CGPoint(x: 0, y: -0.6))
                    : AlienPose(lid: look.restingLid, mouth: look.restingMouth, gaze: CGPoint(x: -0.7, y: 0.2))
                DenDrawing.alien(look, pose: pose, in: context)
            }
            // Drawn wider than it lays out, so raised hands aren't cut off.
            .frame(width: width * 1.4, height: height)
            .frame(width: width)
            .scaleEffect(x: squashed ? 1.2 : 1, y: squashed ? 0.72 : 1, anchor: .bottom)
            .contentShape(Rectangle())
        }
        .buttonStyle(SolidButtonStyle())
        .overlay(alignment: .top) {
            if talking {
                Text(look.lines[(pokes - 1) % look.lines.count])
                    .font(Theme.title(.caption))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white, in: Capsule())
                    .fixedSize()
                    .offset(y: -20)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(name)
        .accessibilityHint("Pokes it")
        .task(id: pokes) {
            guard pokes > 0 else { return }
            try? await Task.sleep(for: .seconds(0.1))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.5, bounce: 0.65)) { squashed = false }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { talking = false }
        }
    }

    private func poke() {
        pokes += 1
        talking = true
        sound.poke(alien.look.pitch * (1 + Double(pokes % 5) * 0.08))
        if !reduceMotion { withAnimation(.easeOut(duration: 0.08)) { squashed = true } }
    }
}

extension PokeableAlien {
    /// Your alien, or the usual one if nothing has arrived yet.
    init(companion: Companion?, height: CGFloat = 96, cheering: Bool = false) {
        self.init(alien: companion?.alien ?? .sunny, coat: companion?.coat ?? .original, outfit: companion?.outfit ?? Outfit.none, name: companion?.displayName ?? "An alien", height: height, cheering: cheering)
    }
}
