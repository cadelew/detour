import SwiftUI

struct DetourWordmark: View {
    var size: Font.TextStyle = .title2
    var light: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("detour")
                .font(Theme.title(size))
                .foregroundStyle(light ? Theme.canvas : Theme.ink)
            Text(".")
                .font(Theme.title(size))
                .foregroundStyle(Theme.lime)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("detour")
        .accessibilityAddTraits(.isHeader)
    }
}

struct LimeHighlight: View {
    var text: String
    var font: Font = Theme.display()

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Theme.lime)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct DetourPhoto: View {
    var name: String
    var height: CGFloat = 220

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct InterestChip: View {
    var title: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(selected ? Theme.forest : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: Theme.target)
                .background(selected ? Theme.lime : Theme.canvasMuted)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

struct HostAvatarButton: View {
    var initials: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(initials)
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(width: Theme.target, height: Theme.target)
                .background(Theme.lime)
                .clipShape(Circle())
        }
        .accessibilityIdentifier("profile-settings")
        .accessibilityLabel("Profile and settings")
        .accessibilityHint("Opens account, profile, and deletion controls")
    }
}
