import SwiftUI

struct StoryPrimaryButtonStyle: ButtonStyle {
    var onDark: Bool
    var enabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .buttonFace(enabled ? Theme.lime : .white.opacity(onDark ? 0.22 : 0.5),
                        text: enabled ? Theme.ink : onDark ? Theme.canvas : Theme.inkSoft)
            .modifier(Squish(pressed: configuration.isPressed))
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
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(selected ? Theme.lime : .white)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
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
            .modifier(Squish(pressed: configuration.isPressed))
    }
}

struct StoryTopBar: View {
    var page: StoryPage
    var progress: Double
    var isReplay: Bool
    var onBack: () -> Void
    var onSkip: () -> Void
    var onCancel: () -> Void

    private var ink: Color {
        page.usesDarkChrome ? Theme.canvas : Theme.plum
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
            StoryProgressBar(progress: progress, ink: ink)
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

/// One bar, because this many dots would only look like a lot of steps.
struct StoryProgressBar: View {
    var progress: Double
    var ink: Color

    var body: some View {
        Capsule()
            .fill(ink.opacity(0.2))
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(ink)
                        .frame(width: max(10, geo.size.width * progress / Double(StoryPage.lastIndex)))
                }
            }
            .frame(height: 10)
            .padding(.horizontal, Theme.rhythm)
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
                .font(Theme.title())
                .foregroundStyle(light ? Theme.canvas : Theme.ink)
            Text(".")
                .font(Theme.title())
                .foregroundStyle(hidePeriod ? Color.clear : Theme.berry)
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
