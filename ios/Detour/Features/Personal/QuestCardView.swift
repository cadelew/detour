import SwiftUI

struct QuestCardView: View {
    var quest: Quest
    var featured: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Image(Theme.photoName(for: quest.category))
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: featured ? 168 : 132)
                    .clipped()
                PhotoScrim()
                VStack(alignment: .leading, spacing: 6) {
                    Text(PersonalFormatting.category(quest.category).uppercased())
                        .font(.caption.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.lime)
                    Text(quest.title)
                        .font(.system(featured ? .title2 : .title3, design: .serif))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(quest.place)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink.opacity(0.8))
                MetaRow(items: PersonalFormatting.questMeta(quest) + [PersonalFormatting.xp(quest.xp)])
                Text(quest.reason)
                    .font(.subheadline)
                    .foregroundStyle(Theme.forest)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.canvas)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous)
                .stroke(Theme.forest.opacity(featured ? 0.22 : 0.12), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Opens quest details")
    }

    private var accessibilityText: String {
        var parts = [
            quest.title,
            quest.place,
            PersonalFormatting.category(quest.category),
            PersonalFormatting.minutesLabel(quest.totalMinutes),
            PersonalFormatting.cost(quest.costCents),
            PersonalFormatting.xp(quest.xp),
            quest.reason
        ]
        if let distance = PersonalFormatting.distanceLabel(quest.distanceM) {
            parts.insert(distance, at: 4)
        }
        return parts.joined(separator: ", ")
    }
}

struct ActiveSessionCard: View {
    var session: QuestSession
    var now: Date

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Image(Theme.photoName(for: session.quest.category))
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 168)
                .clipped()
            PhotoScrim()
            VStack(alignment: .leading, spacing: 8) {
                Text("IN PROGRESS")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.lime)
                    .clipShape(Capsule())
                Text(session.quest.title)
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(PersonalLogic.isExpired(session, now: now)
                     ? "This window has closed."
                     : "Confirm by \(PersonalFormatting.clock(session.expiresAt)) · \(PersonalFormatting.remaining(until: session.expiresAt, now: now))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.lime)
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 168)
        .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Active quest, \(session.quest.title), \(session.quest.place)")
        .accessibilityHint("Opens the current session")
    }
}
