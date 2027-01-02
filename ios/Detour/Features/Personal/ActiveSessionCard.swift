import SwiftUI

struct ActiveSessionCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var session: QuestSession
    var now: Date

    @State private var ranOut = false

    var body: some View {
        let expired = ranOut || PersonalLogic.isExpired(session, now: now)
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
            Text(session.quest.title)
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
            HStack(alignment: .bottom, spacing: 12) {
                AlienView(companion: app.companion)
                    .frame(width: 52, height: 60)
                SessionCountdown(session: session, expired: expired, font: Theme.title(.title))
                    .frame(maxWidth: .infinity, alignment: .leading)
                LimeCircleCTA(label: "Open \(session.quest.title)")
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .snappy, value: expired)
        .task(id: session.id) {
            ranOut = false
            if await PersonalLogic.waitForExpiry(session) { ranOut = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Active quest, \(session.quest.title), \(session.quest.place)")
        .accessibilityValue(expired
            ? "This window has closed"
            : "Confirm by \(PersonalFormatting.clock(session.expiresAt)), \(PersonalFormatting.remaining(until: session.expiresAt, now: now))")
        .accessibilityHint("Opens the current session")
    }
}

/// The time left to confirm: a running clock over a bar that drains.
struct SessionCountdown: View {
    var session: QuestSession
    var expired: Bool
    var font: Font

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !expired, let start = WireDate.parse(session.acceptedAt),
               let end = WireDate.parse(session.expiresAt), start < end {
                Text(timerInterval: start...end, countsDown: true)
                    .font(font)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .accessibilityLabel("Time left")
                ProgressView(timerInterval: start...end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(Theme.plum)
                .accessibilityHidden(true)
                Text("Confirm by \(PersonalFormatting.clock(session.expiresAt))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            } else {
                Text("This window has closed")
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .transition(.opacity)
    }
}

extension PersonalLogic {
    /// Returns true once the session's window has closed, or false if the wait is called off.
    static func waitForExpiry(_ session: QuestSession) async -> Bool {
        if let end = WireDate.parse(session.expiresAt), end > .now {
            do { try await Task.sleep(for: .seconds(end.timeIntervalSinceNow)) } catch { return false }
        }
        return true
    }
}
