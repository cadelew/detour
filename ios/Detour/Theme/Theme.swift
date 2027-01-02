import SwiftUI
import UIKit

/// The den's look, shared by the whole app: flat shapes, soft walls, plum ink and white cards.
/// Lime is kept for the main action and for whatever is selected.
enum Theme {
    /// Light text and marks on dark fills. Pages sit on a `wall` instead.
    static let canvas = Color(denHex: 0xFFFDF8)
    static let ink = Color(denHex: 0x2B2140)
    static let inkSoft = ink.opacity(0.78)
    static let plum = Color(denHex: 0x4B3672)
    static let lime = Color(red: 217 / 255, green: 244 / 255, blue: 93 / 255)

    static let sage = Color(denHex: 0xA8D0BB)
    static let sky = Color(denHex: 0xB4D5EC)
    static let peach = Color(denHex: 0xF9C4B8)
    static let lavender = Color(denHex: 0xCFC0E6)
    static let sun = Color(denHex: 0xF6D98C)
    static let pink = Color(denHex: 0xF6C3DA)
    static let berry = Color(red: 201 / 255, green: 36 / 255, blue: 82 / 255)

    static let divider = ink.opacity(0.12)
    static let danger = Color(denHex: 0xA62043)

    static let rhythm: CGFloat = 8
    static let margin: CGFloat = 16
    static let radius: CGFloat = 20
    static let photoRadius: CGFloat = 26
    static let target: CGFloat = 44

    static func display(_ style: Font.TextStyle = .largeTitle) -> Font { title(style) }

    static func title(_ style: Font.TextStyle = .title) -> Font {
        .system(style, design: .rounded).weight(.black)
    }

    static func body(_ style: Font.TextStyle = .body) -> Font {
        .system(style, design: .rounded).weight(.medium)
    }

    /// UIKit draws navigation titles, so they need the rounded face separately.
    @MainActor
    static func styleNavigationTitles() {
        let base = UIFont.systemFont(ofSize: 17, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 17) } ?? base
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.font: font, .foregroundColor: UIColor(ink)]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
    }
}

// MARK: Walls

private struct WallKey: EnvironmentKey {
    static let defaultValue = Theme.sage
}

extension EnvironmentValues {
    var wall: Color {
        get { self[WallKey.self] }
        set { self[WallKey.self] = newValue }
    }
}

private struct TabBarHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// How much of the bottom of the page the app's own tab bar covers.
    var tabBarHeight: CGFloat {
        get { self[TabBarHeightKey.self] }
        set { self[TabBarHeightKey.self] = newValue }
    }
}

/// A page inside a tab: its wall, and room at the end so the tab bar never covers the last button.
struct TabPage: ViewModifier {
    var inSheet = false
    @Environment(\.tabBarHeight) private var tabBarHeight

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: inSheet ? 0 : tabBarHeight)
            }
            .background(WallView())
            .tint(Theme.plum)
    }
}

extension View {
    /// The margins of a tab's page. The safe area already clears the camera, so the top needs little.
    func tabPagePadding() -> some View {
        padding(.horizontal, Theme.margin).padding(.top, 4).padding(.bottom, Theme.margin)
    }
}

/// The page color behind everything. Each tab paints its own.
struct WallView: View {
    @Environment(\.wall) private var wall

    var body: some View { wall.ignoresSafeArea() }
}

// MARK: Cards and buttons

extension Theme {
    /// How far a button stands above its ledge, and how far it drops when pressed.
    static let ledge: CGFloat = 4
    /// Cards sit lower than buttons.
    static let cardLedge: CGFloat = 3

    /// The flat darker edge under a fill: a deeper shade of it, or a soft ink tint under white.
    static func ledgeColor(under fill: Color) -> Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(fill).getRed(&red, green: &green, blue: &blue, alpha: &alpha),
              min(red, green, blue) < 0.95 else { return ink.opacity(0.18) }
        return Color(red: red * 0.8, green: green * 0.8, blue: blue * 0.8)
    }
}

private struct FacePressedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set by `Squish`, so a face inside a pressed label drops onto its ledge.
    var facePressed: Bool {
        get { self[FacePressedKey.self] }
        set { self[FacePressedKey.self] = newValue }
    }
}

/// A fill with a flat ledge under it. Disabled and see-through fills lie flat.
/// The ledge's room is always kept, so nothing moves around it.
private struct Ledge: ViewModifier {
    var fill: Color
    var depth: CGFloat
    /// Fades a disabled face whose caller gave it no disabled colors of its own.
    var dimsWhenDisabled: Bool
    @Environment(\.facePressed) private var pressed
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        let solid = UIColor(fill).cgColor.alpha > 0.99
        content
            .environment(\.facePressed, false)
            .background(fill, in: shape)
            .offset(y: pressed && solid && isEnabled ? depth : 0)
            .background {
                if solid && isEnabled {
                    shape.fill(Theme.ledgeColor(under: fill)).offset(y: depth)
                }
            }
            .padding(.bottom, depth)
            .contentShape(shape)
            .opacity(dimsWhenDisabled && solid && !isEnabled ? 0.5 : 1)
    }
}

extension View {
    func paperCard(_ fill: Color = .white, padding: CGFloat = Theme.margin) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Ledge(fill: fill, depth: Theme.cardLedge, dimsWhenDisabled: false))
    }

    /// The face of a full-width button, for links and pickers that cannot take a `ButtonStyle`.
    func buttonFace(_ fill: Color = Theme.lime, text: Color = Theme.ink) -> some View {
        font(.system(.headline, design: .rounded).weight(.heavy))
            .foregroundStyle(text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52)
            .modifier(Ledge(fill: fill, depth: Theme.ledge, dimsWhenDisabled: true))
    }
}

/// Anything you can press gives a little, like the aliens do.
struct Squish: ViewModifier {
    var pressed: Bool
    /// The one vibration of a press.
    var feel: @MainActor () -> Void = { Haptics.press() }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(\.facePressed, pressed && !reduceMotion)
            .scaleEffect(x: pressed && !reduceMotion ? 1.015 : 1, y: pressed && !reduceMotion ? 0.95 : 1)
            .opacity(pressed && reduceMotion ? 0.8 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.5), value: pressed)
            .onChange(of: pressed) { _, pressed in if pressed { feel() } }
    }
}

struct SquishButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Squish(pressed: configuration.isPressed))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .buttonFace(enabled ? Theme.lime : .white.opacity(0.5), text: enabled ? Theme.ink : Theme.ink.opacity(0.55))
            .modifier(Squish(pressed: configuration.isPressed))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.buttonFace(.white).modifier(Squish(pressed: configuration.isPressed))
    }
}

struct DestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.buttonFace(Theme.danger, text: Theme.canvas).modifier(Squish(pressed: configuration.isPressed))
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
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                content()
            }
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(WallView())
    }
}

/// Set by pages on a dark wall, so the clock and battery turn white.
struct DarkWall: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// The app is always light. Only the status bar follows a dark wall.
struct StatusBarInk: ViewModifier {
    @State private var darkWall = false

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, .light)
            .onPreferenceChange(DarkWall.self) { darkWall = $0 }
            .preferredColorScheme(darkWall ? .dark : .light)
    }
}
