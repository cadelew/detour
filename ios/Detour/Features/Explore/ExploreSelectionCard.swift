import SwiftUI

struct ExploreSelectionCard: View {
    var match: ExploreMatch

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            CategoryArt(category: match.quest.category)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(match.quest.title)
                    .font(Theme.title(.headline))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Label(ExplorePrivacy.straightLineLabel(meters: match.straightLineM), systemImage: "mappin")
                    Text(PersonalFormatting.plusXP(match.quest.xp))
                }
                .font(Theme.body(.caption).weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                Text(match.place.name)
                    .font(Theme.body(.caption))
                    .foregroundStyle(Theme.plum)
                    .fixedSize(horizontal: false, vertical: true)
                Text(ExplorePrivacy.fitCopy(match.fit))
                    .font(Theme.body(.caption2))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            LimeCircleCTA(label: "Open portable quest \(match.quest.title)")
        }
        .padding(12)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
