import SwiftUI
import UIKit

extension View {
    func journalScreen() -> some View {
        modifier(TabPage())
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
                LimeHighlight(text: highlight)
                if !trailing.isEmpty {
                    Text(trailing)
                }
            }
        }
        .font(Theme.title(.largeTitle))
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
                .font(Theme.body(.caption).weight(.semibold))
                .tracking(1.4)
                .foregroundStyle(Theme.plum)
            Text(title)
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(Theme.body(.body))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct LimeCircleCTA: View {
    var label: String

    var body: some View {
        Image(systemName: "arrow.right")
            .font(Theme.body(.headline).weight(.bold))
            .foregroundStyle(Theme.plum)
            .frame(width: Theme.target, height: Theme.target)
            .background(Theme.lime)
            .clipShape(Circle())
            .accessibilityLabel(label)
    }
}

/// The big quest card: a drawing on top, the details on paper underneath.
struct QuestHero: View {
    var quest: Quest
    var height: CGFloat = 190
    /// False on the quest's own page, where the title is already on screen and there is nothing to open.
    var opens = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CategoryArt(category: quest.category)
                .frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius - 4, style: .continuous))

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if opens {
                        Text(quest.title)
                            .font(Theme.title(.title2))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(heroMeta)
                        .font(Theme.body(.subheadline).weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: 8)
                if opens { LimeCircleCTA(label: "Open \(quest.title)") }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
        }
        .paperCard(padding: 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quest.title), \(heroMeta)")
        .accessibilityHint(opens ? "Opens quest details" : "")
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

    /// The narrowest the title may be before the rewards move under it.
    @ScaledMetric private var titleWidth: CGFloat = 140

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            CategoryArt(category: quest.category)
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    titles.frame(idealWidth: titleWidth, maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 4) { rewards }
                        .fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    titles
                    HStack(spacing: 10) { rewards }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Image(systemName: "chevron.right")
                .font(Theme.body(.footnote).weight(.semibold))
                .foregroundStyle(Theme.ink.opacity(0.35))
                .accessibilityHidden(true)
        }
        .paperCard(padding: 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quest.title), \(PersonalFormatting.xp(quest.xp))\(quest.coins.map { ", \($0) coins" } ?? "")")
        .accessibilityHint("Opens quest details")
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(quest.title)
                .font(Theme.body().weight(.semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(PersonalFormatting.questMeta(quest).joined(separator: "  ·  "))
                .font(Theme.body(.caption))
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var rewards: some View {
        Group {
            Text(PersonalFormatting.plusXP(quest.xp))
                .foregroundStyle(Theme.plum)
            if let coins = quest.coins {
                CoinLabel(amount: coins, prefix: "+")
            }
        }
        .font(Theme.body(.subheadline).weight(.semibold))
    }
}

struct LimeButton: View {
    var title: String
    var enabled: Bool = true
    var busy: Bool = false
    var action: () -> Void

    var body: some View {
        // Busy stays lit and spinning; it just ignores taps.
        Button { if !busy { action() } } label: {
            HStack(spacing: 8) {
                if busy {
                    ProgressView()
                        .tint(Theme.ink)
                }
                Text(title)
            }
            .buttonFace(enabled ? Theme.lime : .white.opacity(0.5), text: enabled ? Theme.ink : Theme.inkSoft)
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(!enabled)
        .allowsHitTesting(!busy)
        .accessibilityLabel(title)
        .accessibilityValue(busy ? "In progress" : "")
    }
}

struct QuietButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(SecondaryButtonStyle())
    }
}

struct StatusPanel: View {
    var title: String
    var message: String? = nil
    var retryTitle: String? = "Try again"
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
            if let message {
                Text(message)
                    .font(Theme.body())
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let retry, let retryTitle {
                LimeButton(title: retryTitle, action: retry)
            }
        }
        .paperCard()
    }
}

struct LoadingPanel: View {
    var label: String

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .tint(Theme.plum)
            Text(label)
                .font(Theme.body(.body))
                .foregroundStyle(Theme.inkSoft)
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
            .font(Theme.body(.subheadline))
            .foregroundStyle(Theme.inkSoft)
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
            .font(Theme.body(.subheadline))
            .foregroundStyle(Theme.ink)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.sun, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onAppear { Haptics.failure() }
            .accessibilityLabel("Error: \(message)")
    }
}

struct MemoryMosaicTile: View {
    var memory: Memory
    var image: UIImage?
    var height: CGFloat

    var body: some View {
        HungPicture(category: memory.category, image: image, height: height, tilt: tilt) {
            Text(memory.title)
                .font(Theme.title(.caption))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(2, reservesSpace: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(memory.title), \(memory.place)")
        .accessibilityHint("Opens this memory")
    }

    /// Crooked, but always the same amount for the same memory.
    private var tilt: Double {
        Double(memory.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 5 - 2) * 0.9
    }
}
