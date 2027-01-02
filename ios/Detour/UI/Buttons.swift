import SwiftUI

/// A text-only button with a full-size target. Set a font or color on the label to change the look.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(QuietFace(destructive: configuration.role == .destructive))
            .modifier(Squish(pressed: configuration.isPressed))
    }
}

private struct QuietFace: ViewModifier {
    var destructive: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .font(Theme.body(.subheadline).weight(.bold))
            .foregroundStyle(destructive ? Theme.danger : Theme.plum)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// A round white button showing one symbol. `label` is what VoiceOver reads.
struct CircleIconButton: View {
    var systemName: String
    var label: String
    var action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .frame(width: Theme.target, height: Theme.target)
                .background(.white, in: Circle())
                .contentShape(Circle())
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityLabel(label)
    }
}

/// A capsule choice, lime when selected.
struct ChipButton: View {
    var title: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(selected ? Theme.plum : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minWidth: Theme.target, minHeight: Theme.target)
                .background(selected ? Theme.lime : .white, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(ChipStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct ChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Squish(pressed: configuration.isPressed, feel: { Haptics.tick() }))
    }
}

#Preview {
    struct Demo: View {
        @State private var on = true
        var body: some View {
            VStack(spacing: 16) {
                HStack {
                    ChipButton(title: "Food", selected: on) { on.toggle() }
                    ChipButton(title: "Sports", selected: !on) { on.toggle() }
                    CircleIconButton(systemName: "xmark", label: "Close") {}
                }
                Button("Not now") {}.buttonStyle(QuietButtonStyle())
                Button("Primary") {}.buttonStyle(PrimaryButtonStyle())
                Button("Secondary") {}.buttonStyle(SecondaryButtonStyle())
                Button("Destructive") {}.buttonStyle(DestructiveButtonStyle())
                Button("Disabled") {}.buttonStyle(PrimaryButtonStyle(enabled: false))
                Text("A card").paperCard()
                Text("A plum card").foregroundStyle(Theme.canvas).paperCard(Theme.plum)
            }
            .padding(Theme.margin)
            .frame(maxHeight: .infinity)
            .background(Theme.sage)
        }
    }
    return Demo()
}
