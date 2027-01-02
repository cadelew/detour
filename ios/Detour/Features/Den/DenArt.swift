import SwiftUI

extension Color {
    init(denHex hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum DenPalette {
    static let ink = Theme.ink
    static let grape = Color(denHex: 0x6F5594)
    static let sky = Theme.sage
    static let sun = Theme.sun
    static let coral = Color(denHex: 0xF7A596)
    static let lime = Theme.lime
    static let stamp = Theme.berry

    static func title(_ style: Font.TextStyle) -> Font {
        Theme.title(style)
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
            .contentShape(shape)
            .modifier(Squish(pressed: configuration.isPressed))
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

enum Alien: String, CaseIterable, Codable, Sendable {
    case sunny = "sunny"
    case oneEye = "oneEye"
    case noodle = "noodle"

    /// A stand-in for someone whose alien hasn't reached their account yet.
    /// Stable for everyone in the crew: the API lists members in the same order on every phone.
    static func forMember(at index: Int) -> Alien { allCases[index % allCases.count] }
}

/// A still alien, for cards outside the den.
struct AlienView: View {
    let alien: Alien
    var coat = AlienCoat.original
    var outfit = Outfit.none

    /// The curl and the tallest hat, plus the gap under the feet.
    private static let headroom: CGFloat = 35

    var body: some View {
        Canvas { context, size in
            let look = alien.look(coat, outfit: outfit)
            let scale = min(size.width / (look.width * 2 + 24), size.height / (look.height + Self.headroom))
            context.translateBy(x: size.width / 2, y: size.height - 4 * scale)
            context.scaleBy(x: scale, y: scale)
            DenDrawing.alien(look, pose: AlienPose(lid: look.restingLid, mouth: look.restingMouth), in: context)
        }
        .aspectRatio((alien.look.width * 2 + 24) / (alien.look.height + Self.headroom), contentMode: .fit)
        .accessibilityHidden(true)
    }
}

extension AlienView {
    /// Your alien, or the usual one if nothing has arrived yet.
    init(companion: Companion?) {
        self.init(alien: companion?.alien ?? .sunny, coat: companion?.coat ?? .original, outfit: companion?.outfit ?? Outfit.none)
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
                    Button { attempt += 1 } label: {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.title3)
                            .foregroundStyle(DenPalette.ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SquishButtonStyle())
                    .accessibilityLabel("Try photo again")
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
