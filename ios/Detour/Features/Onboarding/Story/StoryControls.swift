import SwiftUI

struct StoryPrimaryButtonStyle: ButtonStyle {
    var onDark: Bool
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.body(.headline))
            .foregroundStyle(onDark ? Theme.forest : Theme.canvas)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, Theme.margin)
            .background(enabled ? (onDark ? Theme.lime : Theme.forest) : Theme.canvasMuted)
            .clipShape(Capsule())
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct StoryChoiceButton: View {
    var title: String
    var selected: Bool
    var enabled: Bool = true
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.body(.headline))
                .foregroundStyle(selected ? Theme.forest : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: Theme.target)
                .padding(.horizontal, 12)
                .background(selected ? Theme.lime : Color.white.opacity(0.72))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(StoryPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

struct StoryPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct StoryTopBar: View {
    var page: StoryPage
    var isReplay: Bool
    var onBack: () -> Void
    var onSkip: () -> Void
    var onCancel: () -> Void

    private var ink: Color {
        page == .payoff || page == .cravings ? Theme.canvas : Theme.forest
    }

    var body: some View {
        HStack {
            if page != .welcome {
                Button("Back", action: onBack)
                    .font(Theme.body(.headline))
                    .foregroundStyle(ink)
                    .frame(minHeight: Theme.target)
                    .accessibilityIdentifier("story-back")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            Spacer()
            Text("Step \(page.rawValue + 1) of 7")
                .font(Theme.body(.footnote).weight(.semibold))
                .foregroundStyle(ink)
                .accessibilityIdentifier("story-progress")
                .accessibilityLabel("Step \(page.rawValue + 1) of 7")
            Spacer()
            if isReplay {
                Button("Cancel", action: onCancel)
                    .font(Theme.body(.headline))
                    .foregroundStyle(ink)
                    .frame(minHeight: Theme.target)
                    .accessibilityIdentifier("replay-cancel")
            } else if page != .launch {
                Button("Skip", action: onSkip)
                    .font(Theme.body(.headline))
                    .foregroundStyle(ink)
                    .frame(minHeight: Theme.target)
                    .accessibilityIdentifier("story-skip")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, Theme.margin)
    }
}
