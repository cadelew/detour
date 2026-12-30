import SwiftUI

struct QuestSessionView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var session: QuestSession

    @State private var completing = false
    @State private var abandoning = false
    @State private var confirmAbandon = false
    @State private var actionError: String?
    @State private var expired = false
    @State private var outcome: CompleteOutcome?
    @State private var boundUserId: String?

    var body: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                VStack(alignment: .leading, spacing: 24) {
                    DetourWordmark()

                    JournalMasthead(
                        kicker: "Quest session",
                        title: session.quest.title,
                        subtitle: session.quest.place
                    )

                    QuestPhotoHero(quest: session.quest, height: 220)

                    sessionClock(now: context.date)

                    Text(session.quest.description)
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Safety")
                            .font(.system(.title3, design: .serif))
                            .foregroundStyle(Theme.ink)
                        Text(session.quest.safety)
                            .font(.body)
                            .foregroundStyle(Theme.ink.opacity(0.84))
                    }

                    Text("Self-confirm when you have done this. Detour does not verify attendance, location, or a photo.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink.opacity(0.72))

                    if let actionError {
                        ErrorText(message: actionError)
                        QuietButton(title: "Retry complete") {
                            Task { await complete() }
                        }
                    }

                    if expired || PersonalLogic.isExpired(session, now: context.date) {
                        StatusPanel(
                            title: "This window has closed",
                            message: "The two-hour session expired. You can leave it and pick another quest from Today.",
                            retryTitle: "Leave quest",
                            retry: { confirmAbandon = true }
                        )
                    } else {
                        LimeButton(title: "I did this", busy: completing) {
                            Task { await complete() }
                        }
                        QuietButton(title: "Leave this quest") {
                            confirmAbandon = true
                        }
                    }
                }
                .padding(16)
                .onChange(of: context.date) { _, date in
                    expired = PersonalLogic.isExpired(session, now: date)
                }
            }
        }
        .journalScreen()
        .navigationTitle("In progress")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $outcome) { result in
            CompletionView(memory: result.memory, totalXP: result.totalXP)
        }
        .confirmationDialog("Leave this quest?", isPresented: $confirmAbandon, titleVisibility: .visible) {
            Button("Leave quest", role: .destructive) {
                Task { await abandon() }
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("This ends the current session. You can accept another quest afterward.")
        }
        .onAppear {
            if boundUserId != app.userId {
                boundUserId = app.userId
                actionError = nil
                outcome = nil
            }
            expired = PersonalLogic.isExpired(session)
        }
    }

    private func sessionClock(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(PersonalLogic.isExpired(session, now: now) ? "WINDOW CLOSED" : "CONFIRM BY")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.forest)
            Text(PersonalFormatting.clock(session.expiresAt))
                .font(.system(.title, design: .serif))
                .foregroundStyle(Theme.ink)
            Text(PersonalFormatting.remaining(until: session.expiresAt, now: now))
                .font(.body)
                .foregroundStyle(Theme.ink.opacity(0.78))
            Text("Accepted \(PersonalFormatting.clock(session.acceptedAt))")
                .font(.footnote)
                .foregroundStyle(Theme.ink.opacity(0.65))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.lime.opacity(0.28))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func complete() async {
        completing = true
        actionError = nil
        defer { completing = false }
        let userId = app.userId
        do {
            let result = try await PersonalAPI.complete(app.api, sessionId: session.id)
            guard userId == app.userId else { return }
            app.invalidate()
            outcome = result
        } catch {
            guard userId == app.userId else { return }
            if PersonalFailure.isExpired(error) || PersonalFailure.isUnavailable(error) {
                expired = true
            }
            actionError = PersonalFailure.message(for: error)
        }
    }

    private func abandon() async {
        abandoning = true
        actionError = nil
        defer { abandoning = false }
        let userId = app.userId
        do {
            try await PersonalAPI.abandon(app.api, sessionId: session.id)
            guard userId == app.userId else { return }
            app.invalidate()
            dismiss()
        } catch {
            guard userId == app.userId else { return }
            actionError = PersonalFailure.message(for: error)
        }
    }
}

extension CompleteOutcome: Hashable {
    static func == (lhs: CompleteOutcome, rhs: CompleteOutcome) -> Bool {
        lhs.memory == rhs.memory && lhs.totalXP == rhs.totalXP
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(memory)
        hasher.combine(totalXP)
    }
}
