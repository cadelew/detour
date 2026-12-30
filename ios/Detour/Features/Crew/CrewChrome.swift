import SwiftUI

enum CrewChrome {
    static let margin: CGFloat = 16
    static let radius: CGFloat = 16
    static let rhythm: CGFloat = 8
    static let target: CGFloat = 44
}

struct CrewScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.canvas.ignoresSafeArea())
            .tint(Theme.forest)
    }
}

extension View {
    func crewScreen() -> some View {
        modifier(CrewScreenBackground())
    }
}

struct CrewWordmark: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("detour")
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text(".")
                .font(.system(.title3, design: .serif).weight(.bold))
                .foregroundStyle(Theme.lime)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("detour")
        .accessibilityAddTraits(.isHeader)
    }
}

struct CrewTitle: View {
    let text: String
    var size: Font.TextStyle = .largeTitle

    var body: some View {
        Text(text)
            .font(.system(size, design: .serif).weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct CrewHeadline: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.largeTitle, design: .serif).weight(.regular))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct CrewEyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Theme.ink.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CrewBodyText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct CrewMutedText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.ink.opacity(0.68))
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct CrewCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: CrewChrome.rhythm) {
            content
        }
        .padding(CrewChrome.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous)
                .stroke(Theme.ink.opacity(0.08), lineWidth: 1)
        )
    }
}

struct CrewPrimaryButton: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(maxWidth: .infinity)
                .frame(minHeight: CrewChrome.target)
                .background(enabled ? Theme.lime : Theme.lime.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous))
        }
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

struct CrewSecondaryButton: View {
    let title: String
    var role: ButtonRole? = nil
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(role == .destructive ? Color.red : Theme.forest)
                .frame(maxWidth: .infinity)
                .frame(minHeight: CrewChrome.target)
                .background(Theme.canvas)
                .clipShape(RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous)
                        .stroke(Theme.forest.opacity(0.25), lineWidth: 1)
                )
        }
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

struct CrewBanner: View {
    let text: String
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: CrewChrome.rhythm) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let retry {
                Button("Try again", action: retry)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.forest)
                    .frame(minHeight: CrewChrome.target, alignment: .leading)
            }
        }
        .padding(CrewChrome.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.lime.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct CrewEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.ink)
            CrewMutedText(text: detail)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CrewInitialsAvatar: View {
    let handle: String
    var size: CGFloat = 44

    var body: some View {
        Text(CrewLogic.initials(for: handle))
            .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.forest)
            .frame(width: size, height: size)
            .background(Theme.lime)
            .clipShape(Circle())
            .overlay(Circle().stroke(Theme.canvas, lineWidth: 2))
            .accessibilityLabel(handle)
    }
}

struct CrewMemberStack: View {
    let members: [Member]
    var limit: Int = 4

    var body: some View {
        let visible = CrewLogic.visibleMembers(members, limit: limit)
        HStack(spacing: -10) {
            ForEach(visible.shown) { member in
                CrewInitialsAvatar(handle: member.handle)
            }
            if visible.extra > 0 {
                Text("+\(visible.extra)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.forest)
                    .frame(width: 44, height: 44)
                    .background(Theme.canvasMuted)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.canvas, lineWidth: 2))
                    .accessibilityLabel("\(visible.extra) more members")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct CrewPollOptionRow: View {
    let label: String
    let votes: Int
    var selected: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .stroke(selected ? Theme.forest : Theme.ink.opacity(0.25), lineWidth: 1.5)
                .background(Circle().fill(selected ? Theme.lime : Color.clear))
                .frame(width: 22, height: 22)
                .overlay {
                    if selected {
                        Circle()
                            .fill(Theme.forest)
                            .frame(width: 8, height: 8)
                    }
                }
                .accessibilityHidden(true)
            Text(label)
                .font(.body)
                .foregroundStyle(Theme.ink)
            Spacer()
            Text("\(votes) vote\(votes == 1 ? "" : "s")")
                .font(.subheadline)
                .foregroundStyle(Theme.ink.opacity(0.6))
        }
        .frame(minHeight: CrewChrome.target)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CrewLoadingState: View {
    let label: String

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.ink.opacity(0.7))
        }
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }
}

struct CrewStatusChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.forest)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.lime.opacity(0.55))
            .clipShape(Capsule())
            .accessibilityLabel(text)
    }
}

struct CrewDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.ink.opacity(0.1))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

struct CrewField: View {
    let title: String
    @Binding var text: String
    var prompt: String
    var axis: Axis = .horizontal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            TextField(prompt, text: $text, axis: axis)
                .textInputAutocapitalization(axis == .vertical ? .sentences : .never)
                .autocorrectionDisabled(axis == .horizontal)
                .padding(12)
                .frame(minHeight: CrewChrome.target)
                .background(Color.white.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Theme.ink.opacity(0.12), lineWidth: 1)
                )
                .accessibilityLabel(title)
        }
    }
}
