import SwiftUI
import UIKit

struct JournalBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.canvas.ignoresSafeArea())
            .tint(Theme.forest)
    }
}

extension View {
    func journalScreen() -> some View {
        modifier(JournalBackground())
    }
}

struct HighlighterHeadline: View {
    var leading: String
    var prefix: String = ""
    var highlight: String
    var trailing: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(leading)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if !prefix.isEmpty {
                    Text(prefix)
                }
                Text(highlight)
                    .background(alignment: .bottom) {
                        Theme.lime
                            .frame(height: 12)
                            .offset(y: 2)
                            .padding(.horizontal, -3)
                    }
                if !trailing.isEmpty {
                    Text(trailing)
                }
            }
        }
        .font(.system(.largeTitle, design: .serif))
        .foregroundStyle(Theme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct JournalMasthead: View {
    var kicker: String
    var title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kicker.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.4)
                .foregroundStyle(Theme.forest)
            Text(title)
                .font(.system(.largeTitle, design: .serif))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(Theme.ink.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CategoryPhoto: View {
    var category: String
    var fallbackHero: Bool = false

    var body: some View {
        Image(fallbackHero ? "DetourHero" : Theme.photoName(for: category))
            .resizable()
            .scaledToFill()
    }
}

struct PhotoScrim: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color.black.opacity(0.08),
                Color.black.opacity(0.28),
                Color.black.opacity(0.78)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .accessibilityHidden(true)
    }
}

struct LimeCircleCTA: View {
    var label: String

    var body: some View {
        Image(systemName: "arrow.right")
            .font(.headline.weight(.bold))
            .foregroundStyle(Theme.forest)
            .frame(width: Theme.target, height: Theme.target)
            .background(Theme.lime)
            .clipShape(Circle())
            .accessibilityLabel(label)
    }
}

struct QuestPhotoHero: View {
    var quest: Quest
    var photoName: String = ""
    var height: CGFloat = 292

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Image(photoName.isEmpty ? Theme.photoName(for: quest.category) : photoName)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .clipped()

            PhotoScrim()

            VStack(alignment: .leading, spacing: 10) {
                Text("QUEST")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.lime)
                    .clipShape(Capsule())

                Text(quest.title)
                    .font(.system(.title, design: .serif))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 1)

                HStack(alignment: .center, spacing: 12) {
                    Text(heroMeta)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.94))
                    Spacer(minLength: 8)
                    LimeCircleCTA(label: "Open \(quest.title)")
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quest.title), \(heroMeta)")
        .accessibilityHint("Opens quest details")
    }

    private var heroMeta: String {
        var parts = [PersonalFormatting.compactMinutes(quest.totalMinutes), PersonalFormatting.plusXP(quest.xp)]
        if quest.costCents <= 0 {
            parts.insert("Free", at: 1)
        }
        return parts.joined(separator: "  ·  ")
    }
}

struct CompactQuestRow: View {
    var quest: Quest

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(Theme.photoName(for: quest.category))
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 56)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(quest.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(PersonalFormatting.questMeta(quest).joined(separator: "  ·  "))
                    .font(.caption)
                    .foregroundStyle(Theme.ink.opacity(0.7))
            }

            Spacer(minLength: 8)

            Text(PersonalFormatting.plusXP(quest.xp))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.forest)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.ink.opacity(0.35))
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: Theme.target)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quest.title), \(PersonalFormatting.xp(quest.xp))")
        .accessibilityHint("Opens quest details")
    }
}

struct LimeButton: View {
    var title: String
    var enabled: Bool = true
    var busy: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy {
                    ProgressView()
                        .tint(Theme.forest)
                }
                Text(title)
                    .font(.headline)
            }
            .foregroundStyle(Theme.forest)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(enabled ? Theme.lime : Theme.lime.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled || busy)
        .accessibilityLabel(title)
    }
}

struct ForestButton: View {
    var title: String
    var role: ButtonRole? = nil
    var action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.canvas)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Theme.forest)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct QuietButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.forest)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.forest, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct JournalChip: View {
    var title: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Theme.forest : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(selected ? Theme.lime : Theme.canvas)
                .overlay(
                    Capsule()
                        .stroke(Theme.forest.opacity(selected ? 0 : 0.22), lineWidth: 1)
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityLabel(title)
    }
}

struct StatusPanel: View {
    var title: String
    var message: String
    var retryTitle: String? = "Try again"
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(.title2, design: .serif))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.body)
                .foregroundStyle(Theme.ink.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            if let retry, let retryTitle {
                LimeButton(title: retryTitle, action: retry)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.canvas)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.forest.opacity(0.18), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct LoadingPanel: View {
    var label: String

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .tint(Theme.forest)
            Text(label)
                .font(.body)
                .foregroundStyle(Theme.ink.opacity(0.75))
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }
}

struct MetaRow: View {
    var items: [String]

    var body: some View {
        Text(items.filter { !$0.isEmpty }.joined(separator: "  ·  "))
            .font(.subheadline)
            .foregroundStyle(Theme.ink.opacity(0.78))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.ink.opacity(0.12))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

struct ErrorText: View {
    var message: String

    var body: some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(Theme.ink)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.lime.opacity(0.35))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityLabel("Error: \(message)")
    }
}

struct MemoryMosaicTile: View {
    var memory: Memory
    var image: UIImage?
    var height: CGFloat

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(Theme.photoName(for: memory.category))
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()

            PhotoScrim()

            Text(memory.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .padding(10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(memory.title), \(memory.place)")
        .accessibilityHint("Opens this memory")
    }
}
