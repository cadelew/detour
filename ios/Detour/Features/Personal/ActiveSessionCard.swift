import SwiftUI

struct ActiveSessionCard: View {
    var session: QuestSession
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CategoryArt(category: session.quest.category)
                .frame(height: 140)
                .overlay(alignment: .topLeading) {
                    Text("In progress")
                        .font(Theme.title(.caption))
                        .foregroundStyle(Theme.canvas)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.berry, in: Capsule())
                        .rotationEffect(.degrees(-3))
                        .padding(10)
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius - 4, style: .continuous))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.quest.title)
                        .font(Theme.title(.title2))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(PersonalLogic.isExpired(session, now: now)
                         ? "This window has closed."
                         : "Confirm by \(PersonalFormatting.clock(session.expiresAt)) · \(PersonalFormatting.remaining(until: session.expiresAt, now: now))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: 8)
                LimeCircleCTA(label: "Open \(session.quest.title)")
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Active quest, \(session.quest.title), \(session.quest.place)")
        .accessibilityHint("Opens the current session")
    }
}
