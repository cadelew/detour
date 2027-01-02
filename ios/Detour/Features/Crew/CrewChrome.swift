import SwiftUI

enum CrewChrome {
    static let margin: CGFloat = 16
    static let radius = Theme.radius
    static let rhythm: CGFloat = 8
    static let target: CGFloat = 44
}

extension View {
    func crewScreen(inSheet: Bool = false) -> some View {
        modifier(TabPage(inSheet: inSheet))
    }
}

struct CrewTitle: View {
    let text: String
    var size: Font.TextStyle = .largeTitle

    var body: some View {
        Text(text)
            .font(Theme.title(size))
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
            .font(Theme.title(.largeTitle))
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
            .font(Theme.body(.caption).weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Theme.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CrewBodyText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.body(.body))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct CrewMutedText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.body(.subheadline))
            .foregroundStyle(Theme.inkSoft)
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
        .paperCard()
    }
}

struct CrewPrimaryButton: View {
    let title: String
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(PrimaryButtonStyle(enabled: enabled))
            .disabled(!enabled)
    }
}

struct CrewSecondaryButton: View {
    let title: String
    var role: ButtonRole? = nil
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            // A hairline keeps this readable as a button inside a white card.
            Text(title)
                .buttonFace(.white, text: role == .destructive ? Theme.danger : Theme.ink)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                        .strokeBorder(Theme.ink.opacity(0.14), lineWidth: 2)
                        .padding(.bottom, Theme.ledge)
                )
                .opacity(enabled ? 1 : 0.55)
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(!enabled)
    }
}

struct CrewBanner: View {
    let text: String
    /// Off when the caller already plays its own vibration.
    var buzz = true
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: CrewChrome.rhythm) {
            Text(text)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let retry {
                Button("Try again", action: retry)
                    .buttonStyle(QuietButtonStyle())
            }
        }
        .padding(CrewChrome.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.sun)
        .clipShape(RoundedRectangle(cornerRadius: CrewChrome.radius, style: .continuous))
        .onAppear { if buzz { Haptics.warning() } }
        .accessibilityElement(children: retry == nil ? .combine : .contain)
    }
}

struct CrewEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
            CrewMutedText(text: detail)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Everyone's own alien, the same one they are in the den. Only an outline until you've met.
struct CrewAvatar: View {
    @Environment(AppModel.self) private var app
    let member: Member
    let members: [Member]
    var size: CGFloat = 44

    var body: some View {
        let index = members.firstIndex { $0.id == member.id } ?? 0
        let theirs = member.id == app.userId ? app.companion : member.alien
        let alien = theirs?.alien ?? .forMember(at: index)
        let walls = [Theme.lavender, Theme.sky, Theme.sun]
        walls[index % walls.count]
            .overlay(alignment: .top) {
                let portrait = AlienView(alien: alien, coat: theirs?.coat ?? .original, outfit: theirs?.outfit ?? Outfit.none)
                portrait
                    .overlay { if !app.strangers(in: [member]).isEmpty { Theme.plum.mask(portrait) } }
                    .frame(width: size * (alien == .noodle ? 0.58 : 0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(y: size * 0.1)
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(member.handle)
    }
}

struct CrewMemberStack: View {
    let members: [Member]
    var limit: Int = 4

    var body: some View {
        let visible = CrewLogic.visibleMembers(members, limit: limit)
        HStack(spacing: -10) {
            ForEach(visible.shown) { member in
                CrewAvatar(member: member, members: members)
            }
            if visible.extra > 0 {
                Text("+\(visible.extra)")
                    .font(Theme.body(.caption).weight(.semibold))
                    .foregroundStyle(Theme.plum)
                    .frame(width: 44, height: 44)
                    .background(Color.white)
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
                .stroke(selected ? Theme.plum : Theme.ink.opacity(0.25), lineWidth: 1.5)
                .background(Circle().fill(selected ? Theme.lime : Color.clear))
                .frame(width: 22, height: 22)
                .overlay {
                    if selected {
                        Circle()
                            .fill(Theme.plum)
                            .frame(width: 8, height: 8)
                    }
                }
                .accessibilityHidden(true)
            Text(label)
                .font(Theme.body(.body))
                .foregroundStyle(Theme.ink)
            Spacer()
            CountingText(value: votes, suffix: votes == 1 ? " vote" : " votes")
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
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
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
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
            .font(Theme.body(.caption).weight(.semibold))
            .foregroundStyle(Theme.plum)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.sun)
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
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.ink)
            TextField(prompt, text: $text, axis: axis)
                .textInputAutocapitalization(axis == .vertical ? .sentences : .never)
                .autocorrectionDisabled(axis == .horizontal)
                .font(Theme.body(.body))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, CrewChrome.margin)
                .padding(.vertical, 12)
                .frame(minHeight: CrewChrome.target)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .accessibilityLabel(title)
        }
    }
}
