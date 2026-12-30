import SwiftUI

struct ExploreSelectionCard: View {
    var match: ExploreMatch

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(Theme.photoName(for: match.quest.category))
                .resizable()
                .scaledToFill()
                .frame(width: 72, height: 72)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(match.quest.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Label(ExplorePrivacy.straightLineLabel(meters: match.straightLineM), systemImage: "mappin")
                    Text(PersonalFormatting.plusXP(match.quest.xp))
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink.opacity(0.72))
                Text(match.place.name)
                    .font(.caption)
                    .foregroundStyle(Theme.forest)
                    .fixedSize(horizontal: false, vertical: true)
                Text(ExplorePrivacy.fitCopy(match.fit))
                    .font(.caption2)
                    .foregroundStyle(Theme.ink.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            LimeCircleCTA(label: "Open portable quest \(match.quest.title)")
        }
        .padding(12)
        .background(Color.white.opacity(0.94))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Theme.ink.opacity(0.12), radius: 16, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens the portable quest, not a saved destination")
    }

    private var accessibilityText: String {
        [
            match.quest.title,
            match.place.name,
            ExplorePrivacy.straightLineLabel(meters: match.straightLineM),
            PersonalFormatting.xp(match.quest.xp),
            ExplorePrivacy.fitCopy(match.fit)
        ].joined(separator: ", ")
    }
}
