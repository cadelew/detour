import SwiftUI

struct CrewPlanDetailView: View {
    @Environment(AppModel.self) private var app

    let crewId: String
    let planId: String

    @State private var crew: Crew?
    @State private var plan: Plan?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var staleMessage: String?
    @State private var actionMessage: String?
    @State private var isWorking = false
    @State private var confirmOption: PlanOption?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(CrewChrome.margin)
        }
        .crewScreen()
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(showSpinner: false) }
        .task(id: "\(app.userId)-\(app.revision)") { await load(showSpinner: plan == nil) }
        .confirmationDialog(
            "Confirm this plan?",
            isPresented: Binding(
                get: { confirmOption != nil },
                set: { if !$0 { confirmOption = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Confirm plan") {
                if let option = confirmOption {
                    Task { await confirm(option) }
                }
            }
            Button("Keep polling", role: .cancel) { confirmOption = nil }
        } message: {
            if let plan {
                Text("This locks the poll. Current overlap count is \(plan.freeCount). If that number changed, confirmation will stop so you can review.")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && plan == nil {
            CrewLoadingState(label: "Loading plan")
        } else if let errorMessage, plan == nil {
            CrewBanner(text: errorMessage) {
                Task { await load(showSpinner: true) }
            }
        } else if let plan {
            if let staleMessage {
                CrewBanner(text: staleMessage) {
                    Task { await load(showSpinner: false) }
                }
            }
            if let actionMessage {
                CrewBanner(text: actionMessage)
            }
            header(plan)
            options(plan)
            voteBlock(plan)
            confirmBlock(plan)
            rsvpBlock(plan)
        }
    }

    private func header(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: CrewChrome.rhythm) {
            CrewEyebrow(text: headerEyebrow(plan))
            CrewTitle(text: CrewDate.displayRange(start: plan.start, end: plan.end), size: .title)
            CrewMutedText(text: CrewLogic.participationSummary(in: plan))
            HStack(spacing: 8) {
                CrewStatusChip(text: "\(plan.goingCount) going")
                CrewStatusChip(text: "\(plan.declinedCount) declined")
                if plan.freeCount >= 2 {
                    CrewStatusChip(text: "\(plan.freeCount) free")
                } else {
                    CrewStatusChip(text: "Overlap hidden")
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func headerEyebrow(_ plan: Plan) -> String {
        let now = Date()
        if CrewLogic.planHasStarted(plan, now: now) {
            return CrewLogic.planState(plan) == .confirmed ? "Started" : "Poll closed"
        }
        switch CrewLogic.planState(plan) {
        case .poll: return "Open poll"
        case .confirmed: return "Confirmed"
        case nil: return plan.state
        }
    }

    private func options(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Options")
            CrewCard {
                ForEach(plan.options) { option in
                    CrewPollOptionRow(
                        label: option.label,
                        votes: option.votes,
                        selected: plan.myVoteId == option.id || plan.selectedOptionId == option.id
                    )
                    if plan.myVoteId == option.id {
                        CrewStatusChip(text: "Your vote")
                    }
                    if plan.selectedOptionId == option.id {
                        CrewStatusChip(text: "Host pick")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func voteBlock(_ plan: Plan) -> some View {
        let now = Date()
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Vote")
            if CrewLogic.canVote(plan, now: now) {
                CrewMutedText(text: "A vote is separate from RSVP. You can change it until the host confirms or the start time arrives.")
                ForEach(plan.options) { option in
                    CrewSecondaryButton(
                        title: plan.myVoteId == option.id ? "Voted \(option.label)" : "Vote \(option.label)",
                        enabled: !isWorking
                    ) {
                        Task { await vote(option) }
                    }
                }
            } else if CrewLogic.planState(plan) == .poll {
                CrewEmptyState(
                    title: "Voting closed",
                    detail: "This poll closed when the start time arrived."
                )
            } else {
                CrewMutedText(text: votedClosedCopy(plan))
            }
        }
    }

    private func votedClosedCopy(_ plan: Plan) -> String {
        if let option = CrewLogic.votedOption(in: plan) {
            return "You voted for \(option.label). Voting closed when the host confirmed."
        }
        return "Voting closed when the host confirmed."
    }

    @ViewBuilder
    private func confirmBlock(_ plan: Plan) -> some View {
        if let crew, CrewLogic.canConfirm(crew, userId: app.userId, plan: plan, now: Date()) {
            VStack(alignment: .leading, spacing: 12) {
                CrewEyebrow(text: "Host confirmation")
                CrewMutedText(text: "Confirming rechecks live overlap. A manual time with zero overlap is allowed.")
                ForEach(plan.options) { option in
                    CrewPrimaryButton(title: "Confirm \(option.label)", enabled: !isWorking) {
                        confirmOption = option
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rsvpBlock(_ plan: Plan) -> some View {
        let now = Date()
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "RSVP")
            if CrewLogic.planState(plan) != .confirmed {
                CrewMutedText(text: "RSVP opens after the host confirms. Voting does not RSVP you.")
            } else if CrewLogic.canRSVP(plan, now: now) {
                CrewMutedText(text: "RSVP is independent of your earlier vote.")
                CrewPrimaryButton(
                    title: plan.myRsvp == "going" ? "Going" : "RSVP going",
                    enabled: !isWorking
                ) {
                    Task { await rsvp("going") }
                }
                CrewSecondaryButton(
                    title: plan.myRsvp == "declined" ? "Declined" : "RSVP declined",
                    enabled: !isWorking
                ) {
                    Task { await rsvp("declined") }
                }
            } else {
                CrewEmptyState(
                    title: "RSVP closed",
                    detail: plan.myRsvp == "going"
                        ? "You were going. RSVP closed at the start time."
                        : plan.myRsvp == "declined"
                            ? "You declined. RSVP closed at the start time."
                            : "RSVP closed at the start time."
                )
            }
        }
    }

    @MainActor
    private func load(showSpinner: Bool) async {
        if showSpinner { isLoading = true }
        do {
            let loaded = try await CrewAPI.get(api: app.api, id: crewId)
            crew = loaded
            if let match = loaded.plans.first(where: { $0.id == planId }) {
                plan = match
                errorMessage = nil
                staleMessage = nil
            } else {
                plan = nil
                errorMessage = "This plan is no longer on the crew."
            }
            isLoading = false
        } catch {
            let failure = CrewFailure.from(error)
            isLoading = false
            if failure.accessRevoked {
                crew = nil
                plan = nil
                errorMessage = failure.message
                return
            }
            if plan != nil {
                staleMessage = "Couldn't refresh. Showing the last loaded plan. \(failure.message)"
            } else {
                errorMessage = failure.message
            }
        }
    }

    @MainActor
    private func vote(_ option: PlanOption) async {
        isWorking = true
        actionMessage = nil
        do {
            plan = try await CrewAPI.vote(api: app.api, planId: planId, optionId: option.id)
            Haptics.success()
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func confirm(_ option: PlanOption) async {
        confirmOption = nil
        guard let plan else { return }
        isWorking = true
        actionMessage = nil
        do {
            self.plan = try await CrewAPI.confirm(
                api: app.api,
                planId: planId,
                optionId: option.id,
                expectedFreeCount: plan.freeCount
            )
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            let failure = CrewFailure.from(error)
            actionMessage = failure.message
            if failure == .overlapChanged || failure == .closed {
                await load(showSpinner: false)
            }
        }
    }

    @MainActor
    private func rsvp(_ status: String) async {
        isWorking = true
        actionMessage = nil
        do {
            plan = try await CrewAPI.rsvp(api: app.api, planId: planId, status: status)
            Haptics.success()
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }
}
