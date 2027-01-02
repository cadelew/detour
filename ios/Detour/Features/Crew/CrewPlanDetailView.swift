import SwiftUI

struct CrewPlanDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
    @State private var confirms = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(CrewChrome.margin)
        }
        .overlay { ConfettiBurst(trigger: confirms) }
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
            VStack(spacing: 20) {
                SkeletonCard(height: 120)
                SkeletonRows(count: 3, height: 64)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading plan")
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
            header(plan).entrance(0)
            options(plan).entrance(1)
            confirmBlock(plan).entrance(2)
            rsvpBlock(plan).entrance(3)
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

    /// The options are the vote buttons while the poll is open.
    private func options(_ plan: Plan) -> some View {
        let open = CrewLogic.canVote(plan, now: Date())
        let closed = CrewLogic.planState(plan) == .poll ? "Voting closed" : "Options"
        return VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: open ? "Vote" : closed)
            ForEach(plan.options) { option in
                if open {
                    Button {
                        Task { await vote(option) }
                    } label: {
                        optionCard(option, in: plan, chosen: plan.myVoteId == option.id)
                    }
                    .buttonStyle(SquishButtonStyle())
                    .disabled(isWorking)
                    .accessibilityAddTraits(plan.myVoteId == option.id ? .isSelected : [])
                } else {
                    optionCard(option, in: plan, chosen: plan.selectedOptionId == option.id)
                }
            }
        }
    }

    private func optionCard(_ option: PlanOption, in plan: Plan, chosen: Bool) -> some View {
        VStack(alignment: .leading, spacing: CrewChrome.rhythm) {
            CrewPollOptionRow(label: option.label, votes: option.votes, selected: chosen)
            if plan.myVoteId == option.id {
                CrewStatusChip(text: "Your vote")
            }
            if plan.selectedOptionId == option.id {
                CrewStatusChip(text: "Host pick")
            }
        }
        .paperCard(chosen ? Theme.lime : .white)
    }

    @ViewBuilder
    private func confirmBlock(_ plan: Plan) -> some View {
        if let crew, CrewLogic.canConfirm(crew, userId: app.userId, plan: plan, now: Date()) {
            VStack(alignment: .leading, spacing: 12) {
                CrewEyebrow(text: "Host confirmation")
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
        if CrewLogic.planState(plan) == .confirmed {
            let open = CrewLogic.canRSVP(plan, now: Date())
            VStack(alignment: .leading, spacing: 12) {
                CrewEyebrow(text: open ? "RSVP" : "RSVP closed")
                HStack(spacing: 10) {
                    rsvpChoice("going", title: "Going", in: plan, open: open)
                    rsvpChoice("declined", title: plan.myRsvp == "declined" ? "Declined" : "Decline", in: plan, open: open)
                }
            }
            .transition(.opacity)
        }
    }

    private func rsvpChoice(_ status: String, title: String, in plan: Plan, open: Bool) -> some View {
        let chosen = plan.myRsvp == status
        return Button {
            guard !chosen else { return }
            Task { await rsvp(status) }
        } label: {
            HStack(spacing: 6) {
                if chosen {
                    Image(systemName: "checkmark").accessibilityHidden(true)
                }
                Text(title)
            }
            .buttonFace(chosen ? Theme.lime : .white)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Theme.ink.opacity(chosen ? 0 : 0.14), lineWidth: 2)
                    .padding(.bottom, Theme.ledge)
            )
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(!open || isWorking)
        .accessibilityLabel("RSVP \(status)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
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
            let confirmed = try await CrewAPI.confirm(
                api: app.api,
                planId: planId,
                optionId: option.id,
                expectedFreeCount: plan.freeCount
            )
            Haptics.success()
            confirms += 1
            withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25)) {
                self.plan = confirmed
            }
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
