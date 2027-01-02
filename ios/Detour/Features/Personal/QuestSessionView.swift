import SwiftUI

struct QuestSessionView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.leaveToTabStart) private var leaveToTabStart
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var session: QuestSession

    @State private var completing = false
    @State private var abandoning = false
    @State private var confirmAbandon = false
    @State private var completeError: String?
    @State private var leaveError: String?
    /// Set once the quest is confirmed. This screen never offers it again.
    @State private var finished = false
    @State private var expired = false
    @State private var outcome: CompleteOutcome?
    @State private var boundUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.quest.title)
                        .font(Theme.title(.largeTitle))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(session.quest.place)
                        .font(Theme.body())
                        .foregroundStyle(Theme.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)

                QuestHero(quest: session.quest, opens: false)

                sessionClock

                Text(session.quest.description)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Safety")
                        .font(Theme.title(.title3))
                        .foregroundStyle(Theme.ink)
                    Text(session.quest.safety)
                        .font(.body)
                        .foregroundStyle(Theme.inkSoft)
                }

                Text("Self-confirm when you have done this. Detour does not verify attendance, location, or a photo.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)

                if !finished { actions }
            }
            .padding(16)
        }
        .journalScreen()
        .navigationTitle("In progress")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $outcome) { result in
            CompletionView(
                memory: result.memory,
                totalXP: result.totalXP,
                coins: result.coinsAwarded ?? 0,
                streak: result.streak,
                newBadges: result.newBadges ?? [],
                onDone: leaveToTabStart
            )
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
                completeError = nil
                leaveError = nil
                finished = false
                outcome = nil
            }
            expired = PersonalLogic.isExpired(session)
            // Back on a finished quest with nothing on top of it: there is nothing left to do here.
            if finished && outcome == nil {
                Task {
                    try? await Task.sleep(for: .seconds(0.5))
                    dismiss()
                }
            }
        }
        .task(id: session.id) {
            if await PersonalLogic.waitForExpiry(session) { expired = true }
        }
    }

    private var sessionClock: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                SessionCountdown(session: session, expired: expired, font: Theme.title(.largeTitle))
                Text("Accepted \(PersonalFormatting.clock(session.acceptedAt))")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PokeableAlien(companion: app.companion, height: 88)
        }
        .paperCard()
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .snappy, value: expired)
    }

    @ViewBuilder
    private var actions: some View {
        if let completeError {
            ErrorText(message: completeError)
            if !expired {
                QuietButton(title: "Retry complete") {
                    Task { await complete() }
                }
                .disabled(completing || abandoning)
            }
        }

        if expired {
            LimeButton(title: abandoning ? "Leaving…" : "Leave quest", busy: abandoning) {
                confirmAbandon = true
            }
            leaveFailure
        } else {
            LimeButton(title: "I did this", enabled: !abandoning, busy: completing) {
                Task { await complete() }
            }
            QuietButton(title: abandoning ? "Leaving…" : "Leave this quest") {
                confirmAbandon = true
            }
            .disabled(completing || abandoning)
            leaveFailure
        }
    }

    @ViewBuilder
    private var leaveFailure: some View {
        if let leaveError {
            ErrorText(message: leaveError)
            QuietButton(title: "Retry leave") {
                Task { await abandon() }
            }
            .disabled(completing || abandoning)
        }
    }

    private func complete() async {
        guard !completing, !abandoning, !finished else { return }
        completing = true
        completeError = nil
        leaveError = nil
        defer { completing = false }
        let userId = app.userId
        do {
            let result = try await PersonalAPI.complete(app.api, sessionId: session.id)
            guard userId == app.userId else { return }
            app.invalidate()
            finished = true
            outcome = result
        } catch {
            guard userId == app.userId else { return }
            if PersonalFailure.isExpired(error) || PersonalFailure.isUnavailable(error) {
                expired = true
            }
            completeError = PersonalFailure.message(for: error)
        }
    }

    private func abandon() async {
        guard !completing, !abandoning else { return }
        abandoning = true
        leaveError = nil
        defer { abandoning = false }
        let userId = app.userId
        do {
            try await PersonalAPI.abandon(app.api, sessionId: session.id)
            guard userId == app.userId else { return }
            app.invalidate()
            dismiss()
        } catch {
            guard userId == app.userId else { return }
            leaveError = PersonalFailure.message(for: error)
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
