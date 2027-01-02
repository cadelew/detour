import SwiftUI

/// A small label over a white card of rows.
struct ProfileGroup<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            if let title {
                ProfileSectionLabel(title: title)
            }
            VStack(spacing: 0) { content }
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        }
    }
}

struct ProfileSectionLabel: View {
    var title: String

    var body: some View {
        Text(title)
            .textCase(.uppercase)
            .font(Theme.body(.caption).weight(.bold))
            .tracking(1.2)
            .foregroundStyle(Theme.plum)
            .padding(.horizontal, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The line between two rows, starting under the titles.
struct ProfileDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.divider)
            .frame(height: 1)
            .padding(.leading, 56)
            .accessibilityHidden(true)
    }
}

struct ProfileIcon: View {
    var symbol: String
    var fill: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(fill == Theme.plum || fill == Theme.danger ? .white : Theme.plum)
            .frame(width: 30, height: 30)
            .background(fill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Icon, title, then a value and a chevron. Wrap it in a button or a link.
struct ProfileRow: View {
    var symbol: String
    var fill: Color
    var title: String
    var value: String?
    var color = Theme.ink
    var chevron = true

    var body: some View {
        HStack(spacing: 12) {
            ProfileIcon(symbol: symbol, fill: fill)
            Text(title)
                .font(Theme.body(.body).weight(.semibold))
                .foregroundStyle(color)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(Theme.body(.callout))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.ink.opacity(0.35))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The whole row shades while it is held down.
struct ProfileRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.ink.opacity(0.08) : .clear)
            .onChange(of: configuration.isPressed) { _, pressed in if pressed { Haptics.press() } }
    }
}
