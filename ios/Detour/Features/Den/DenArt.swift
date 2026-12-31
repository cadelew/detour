import SwiftUI

extension Color {
    init(denHex hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum DenPalette {
    static let ink = Color(denHex: 0x2B2140)
    static let grape = Color(denHex: 0x6F5594)
    static let sky = Color(denHex: 0xA8D0BB)
    static let sun = Color(denHex: 0xF6D98C)
    static let coral = Color(denHex: 0xF7A596)
    static let lime = Theme.lime
    static let stamp = Color(red: 201 / 255, green: 36 / 255, blue: 82 / 255)

    static func title(_ style: Font.TextStyle) -> Font {
        .system(style, design: .rounded).weight(.black)
    }

    static func body(_ style: Font.TextStyle = .body) -> Font {
        .system(style, design: .rounded).weight(.semibold)
    }
}

struct CartoonButtonStyle: ButtonStyle {
    var fill = DenPalette.lime
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .font(DenPalette.title(.headline))
            .foregroundStyle(DenPalette.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isEnabled ? fill : Color(white: 0.85), in: shape)
            .scaleEffect(x: configuration.isPressed ? 1.03 : 1, y: configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.5), value: configuration.isPressed)
            .contentShape(shape)
    }
}

extension View {
    func cartoonCard(_ fill: Color, radius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: shape)
    }
}

enum Goblin: String, CaseIterable {
    case sunny = "GoblinSunny"
    case oneEye = "GoblinOneEye"
    case noodle = "GoblinNoodle"

    /// Stable for everyone in the crew: the API lists members in the same order on every phone.
    static func forMember(at index: Int) -> Goblin { allCases[index % allCases.count] }

    static func forMember(_ userId: String, in members: [Member]) -> Goblin {
        forMember(at: members.firstIndex { $0.id == userId } ?? 0)
    }
}

/// A still goblin, for cards outside the den.
struct GoblinView: View {
    let goblin: Goblin

    var body: some View {
        Canvas { context, size in
            let look = goblin.look
            let scale = min(size.width / (look.width * 2 + 24), size.height / (look.height + 26))
            context.translateBy(x: size.width / 2, y: size.height - 4 * scale)
            context.scaleBy(x: scale, y: scale)
            DenDrawing.goblin(look, pose: GoblinPose(lid: look.restingLid, mouth: look.restingMouth), in: context)
        }
        .aspectRatio((goblin.look.width * 2 + 24) / (goblin.look.height + 26), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Holds den photos in memory only while the den is open. Nothing is written to disk.
@MainActor
final class DenPhotoCache {
    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        return cache
    }()

    func image(for loreId: String, api: APIClient) async throws -> UIImage {
        if let hit = cache.object(forKey: loreId as NSString) { return hit }
        let data = try await DenAPI.photo(api: api, loreId: loreId)
        guard let image = UIImage(data: data) else { throw JournalPhotoError.unreadable }
        cache.setObject(image, forKey: loreId as NSString)
        return image
    }
}

struct LorePhotoView: View {
    let loreId: String
    let photos: DenPhotoCache

    @Environment(AppModel.self) private var app
    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        // The overlay keeps wide photos from stretching the frame they sit in.
        DenPalette.sky
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.title3)
                        .foregroundStyle(DenPalette.ink)
                } else {
                    ProgressView().tint(DenPalette.ink)
                }
            }
            .clipped()
            .onAppear { if failed { attempt += 1 } }
            .task(id: "\(loreId)-\(attempt)") {
                failed = false
                do {
                    image = try await photos.image(for: loreId, api: app.api)
                } catch {
                    failed = !Task.isCancelled
                }
            }
    }
}
