import SwiftUI

struct StoryPrimaryButtonStyle: ButtonStyle {
    var onDark: Bool
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        let fill = onDark ? Theme.lime : Theme.forest
        let text = onDark ? Theme.forest : Theme.canvas
        configuration.label
            .font(Theme.body(.headline))
            .foregroundStyle(enabled ? text : (onDark ? Theme.canvas : Theme.forest).opacity(0.75))
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, Theme.margin)
            .background(enabled ? fill : (onDark ? Theme.canvas : Theme.forest).opacity(0.18))
            .clipShape(Capsule())
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct StoryChoiceButton: View {
    var title: String
    var selected: Bool
    var onDark: Bool
    var enabled: Bool = true
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(Theme.body(.headline))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.bold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(selected ? (onDark ? Theme.forest : Theme.canvas) : Theme.ink)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(selected ? (onDark ? Theme.lime : Theme.forest) : Theme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(StoryPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: selected)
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
    var progress: Double
    var isReplay: Bool
    var onPhoto: Bool
    var onBack: () -> Void
    var onSkip: () -> Void
    var onCancel: () -> Void

    private var ink: Color {
        if onPhoto { return Theme.canvas }
        return page.usesDarkChrome ? Theme.canvas : Theme.forest
    }

    var body: some View {
        HStack {
            if page != .welcome {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(ink)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("story-back")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            Spacer()
            StoryProgressCapsules(progress: progress, ink: ink)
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
        .frame(maxWidth: .infinity)
    }
}

struct StoryProgressCapsules: View {
    var progress: Double
    var ink: Color

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<StoryPage.count, id: \.self) { index in
                let fill = min(max(progress - Double(index) + 1, 0), 1)
                let current = abs(progress - Double(index)) < 0.5
                Capsule()
                    .fill(ink.opacity(0.22 + 0.78 * fill))
                    .frame(width: current ? 16 : 6, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("story-progress")
        .accessibilityLabel("Step \(StoryLogic.page(for: progress).rawValue + 1) of \(StoryPage.count)")
    }
}

struct StoryWordmark: View {
    var light: Bool
    var hidePeriod: Bool
    var onPeriodCenter: (CGPoint) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("detour")
                .font(.system(.title, design: .serif).weight(.medium))
                .foregroundStyle(light ? Theme.canvas : Theme.ink)
            Text(".")
                .font(.system(.title, design: .serif).weight(.medium))
                .foregroundStyle(hidePeriod ? Color.clear : Theme.lime)
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .named("story-canvas"))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { point in
                    onPeriodCenter(point)
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("detour")
        .accessibilityAddTraits(.isHeader)
    }
}
