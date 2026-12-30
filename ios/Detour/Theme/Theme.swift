import SwiftUI

enum Theme {
    static let canvas = Color(red: 246 / 255, green: 243 / 255, blue: 235 / 255)
    static let forest = Color(red: 25 / 255, green: 60 / 255, blue: 52 / 255)
    static let lime = Color(red: 217 / 255, green: 244 / 255, blue: 93 / 255)
    static let ink = Color(red: 38 / 255, green: 40 / 255, blue: 36 / 255)

    static let canvasMuted = Color(red: 232 / 255, green: 226 / 255, blue: 212 / 255)
    static let inkSoft = Color(red: 38 / 255, green: 40 / 255, blue: 36 / 255).opacity(0.68)
    static let divider = Color(red: 25 / 255, green: 60 / 255, blue: 52 / 255).opacity(0.14)
    static let danger = Color(red: 122 / 255, green: 42 / 255, blue: 36 / 255)
    static let paper = Color.white.opacity(0.72)
    static let photoScrim = Color.black.opacity(0.42)

    static let rhythm: CGFloat = 8
    static let margin: CGFloat = 16
    static let radius: CGFloat = 16
    static let photoRadius: CGFloat = 24
    static let target: CGFloat = 44

    /// Maps lowercase wire categories to the six editorial photo sets. Unknown values fall back to the hero.
    static func photoName(for category: String) -> String {
        switch category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "outdoors": return "DetourOutdoors"
        case "food": return "DetourFood"
        case "creative": return "DetourCreative"
        case "culture": return "DetourCulture"
        case "social": return "DetourSocial"
        case "sports": return "DetourSports"
        default: return "DetourHero"
        }
    }

    static func display(_ style: Font.TextStyle = .largeTitle) -> Font {
        .system(style, design: .serif).weight(.regular)
    }

    static func title(_ style: Font.TextStyle = .title) -> Font {
        .system(style, design: .serif).weight(.medium)
    }

    static func body(_ style: Font.TextStyle = .body) -> Font {
        .system(style, design: .default)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(.headline))
            .foregroundStyle(Theme.forest)
            .frame(maxWidth: .infinity, minHeight: Theme.target)
            .padding(.horizontal, Theme.margin)
            .background(enabled ? Theme.lime : Theme.canvasMuted)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
            .accessibilityAddTraits(.isButton)
    }
}

/// Full-width pill for the first-run landing CTA. Forest fill keeps the control on-brand and readable.
struct LandingPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(.headline))
            .foregroundStyle(Theme.canvas)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, Theme.margin)
            .background(Theme.forest)
            .clipShape(Capsule())
            .opacity(configuration.isPressed ? 0.82 : 1)
            .accessibilityAddTraits(.isButton)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(.headline))
            .foregroundStyle(Theme.forest)
            .frame(maxWidth: .infinity, minHeight: Theme.target)
            .padding(.horizontal, Theme.margin)
            .background(Theme.canvas)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .stroke(Theme.forest, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(.headline))
            .foregroundStyle(Theme.canvas)
            .frame(maxWidth: .infinity, minHeight: Theme.target)
            .padding(.horizontal, Theme.margin)
            .background(Theme.danger)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct EditorialScreen<Content: View>: View {
    var title: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                if let title {
                    Text(title)
                        .font(Theme.display())
                        .foregroundStyle(Theme.forest)
                        .accessibilityAddTraits(.isHeader)
                }
                content()
            }
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas.ignoresSafeArea())
    }
}
