import SwiftUI
import UIKit

struct CrewHubView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let crewId: String
    var onAccessRevoked: () -> Void

    @State private var crew: Crew?
    @State private var grant: Grant?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var staleMessage: String?
    @State private var actionMessage: String?
    @State private var createdInvite: CreatedInvite?
    @State private var showInviteSheet = false
    @State private var confirmLeave = false
    @State private var confirmRevokeInvite: InviteInfo?
    @State private var safetyMember: Member?
    @State private var isWorking = false
    @State private var onScreen = false
    @State private var landing: CrewLanding?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(CrewChrome.margin)
        }
        .crewScreen()
        .navigationTitle(crew?.name ?? "Crew")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(showSpinner: false) }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .task(id: "\(app.userId)-\(app.revision)") {
            await load(showSpinner: crew == nil)
            await discoverAliens()
        }
        .fullScreenCover(item: $landing) { landing in
            AlienDiscoveryView(strangers: landing.strangers, companion: app.companion, onMeet: app.meetAliens) { self.landing = nil }
        }
        .sheet(isPresented: $showInviteSheet) {
            if let createdInvite {
                CrewInviteTokenSheet(invite: createdInvite) {
                    showInviteSheet = false
                    self.createdInvite = nil
                }
            }
        }
        .sheet(item: $safetyMember) { member in
            CrewSafetySheet(member: member) {
                safetyMember = nil
                onAccessRevoked()
            }
        }
        .confirmationDialog("Leave this crew?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave crew", role: .destructive) {
                Task { await leave() }
            }
            Button("Stay", role: .cancel) {}
        } message: {
            Text("Your availability, votes, and RSVPs for this crew will be removed.")
        }
        .confirmationDialog(
            "Revoke this invite?",
            isPresented: Binding(
                get: { confirmRevokeInvite != nil },
                set: { if !$0 { confirmRevokeInvite = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Revoke invite", role: .destructive) {
                if let invite = confirmRevokeInvite {
                    Task { await revokeInvite(invite) }
                }
            }
            Button("Keep invite", role: .cancel) { confirmRevokeInvite = nil }
        } message: {
            Text("Anyone holding this token will no longer be able to join.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && crew == nil {
            CrewLoadingState(label: "Loading crew")
        } else if let errorMessage, crew == nil {
            CrewBanner(text: errorMessage) {
                Task { await load(showSpinner: true) }
            }
        } else if let crew {
            if let staleMessage {
                CrewBanner(text: staleMessage) {
                    Task { await load(showSpinner: false) }
                }
            }
            if let actionMessage {
                CrewBanner(text: actionMessage)
            }
            header(crew)
            DenDoorwayCard(crewId: crewId)
            membersSection(crew)
            pollsSection(crew)
            plansSection(crew)
            availabilitySection
            if CrewLogic.canManageInvites(crew, userId: app.userId) {
                invitesSection(crew)
            }
            if CrewLogic.canLeave(crew, userId: app.userId) {
                CrewSecondaryButton(title: "Leave crew", role: .destructive, enabled: !isWorking) {
                    confirmLeave = true
                }
            }
        }
    }

    private func header(_ crew: Crew) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            DetourWordmark()
            CrewHeadline(text: crew.name)
            CrewMemberStack(members: crew.members, limit: 5)
            if let handle = CrewLogic.ownerHandle(in: crew) {
                CrewMutedText(text: CrewLogic.isOwner(crew, userId: app.userId) ? "You host this crew" : "Hosted by \(handle)")
            }
        }
    }

    private func membersSection(_ crew: Crew) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Members")
            if crew.members.isEmpty {
                CrewEmptyState(
                    title: "No members loaded",
                    detail: "This crew should always include its host. Refresh if the list looks empty."
                )
            } else {
                CrewCard {
                    ForEach(Array(crew.members.enumerated()), id: \.element.id) { index, member in
                        HStack(spacing: 12) {
                            CrewAvatar(member: member, members: crew.members, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.handle)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                if let line = memberLine(member, in: crew) {
                                    Text(line)
                                        .font(.caption)
                                        .foregroundStyle(Theme.inkSoft)
                                }
                            }
                            Spacer()
                            if member.id != app.userId {
                                Button("Safety") { safetyMember = member }
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.plum)
                                    .frame(minWidth: CrewChrome.target, minHeight: CrewChrome.target)
                                    .accessibilityLabel("Report or block \(member.handle)")
                            }
                        }
                        if index < crew.members.count - 1 {
                            CrewDivider()
                        }
                    }
                }
            }
        }
    }

    private func memberLine(_ member: Member, in crew: Crew) -> String? {
        let mine = member.id == app.userId
        let role = member.id == crew.ownerId ? "Host" : mine ? "You" : nil
        let guiding = (mine ? app.companion : app.strangers(in: [member]).isEmpty ? member.alien : nil).map { "Guiding \($0.name)" }
        let parts = [role, guiding].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Introduces anyone whose alien you haven't met, once this screen has settled.
    @MainActor
    private func discoverAliens() async {
        try? await Task.sleep(for: .seconds(0.6))
        guard !Task.isCancelled, onScreen, landing == nil, let crew else { return }
        guard !showInviteSheet, safetyMember == nil, !confirmLeave, confirmRevokeInvite == nil else { return }
        let strangers = app.strangers(in: crew.members)
        if !strangers.isEmpty { landing = CrewLanding(strangers: strangers) }
    }

    private func pollsSection(_ crew: Crew) -> some View {
        let polls = CrewLogic.openPolls(in: crew, now: Date())
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                CrewEyebrow(text: "Polls")
                Spacer()
            }
            if polls.isEmpty {
                CrewEmptyState(
                    title: "No open poll",
                    detail: CrewLogic.canCreatePlan(crew, userId: app.userId)
                        ? "Find overlap or pick a time, then open a poll with real options."
                        : "When the host opens a poll, the choices and vote counts will show up here."
                )
            } else {
                ForEach(polls) { plan in
                    NavigationLink(value: CrewRoute.plan(crewId, plan.id)) {
                        CrewPollPreview(plan: plan)
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }
        }
    }

    private func invitesSection(_ crew: Crew) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Invites")
            CrewMutedText(text: "Tokens appear once. Copy and send them yourself — Detour does not message anyone.")
            CrewSecondaryButton(title: isWorking ? "Working…" : "Create invite", enabled: !isWorking) {
                Task { await createInvite() }
            }
            if crew.invites.isEmpty {
                CrewEmptyState(
                    title: "No active invites",
                    detail: "Create a token when you want someone to join. Expired or used invites disappear from this list."
                )
            } else {
                ForEach(crew.invites) { invite in
                    CrewCard {
                        Text("Invite")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        if CrewLogic.inviteIsExpired(invite, now: Date()) {
                            CrewMutedText(text: "Expired \(CrewDate.displayDateTime(invite.expiresAt))")
                        } else {
                            CrewMutedText(text: "Expires \(CrewDate.displayDateTime(invite.expiresAt))")
                        }
                        CrewSecondaryButton(title: "Revoke invite", role: .destructive, enabled: !isWorking) {
                            confirmRevokeInvite = invite
                        }
                    }
                }
            }
        }
    }

    private var availabilitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Your availability")
            CrewCard {
                if let grant {
                    if CrewLogic.hasOptedIn(grant) {
                        Text("Opted in")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.plum)
                        CrewMutedText(text: "\(grant.intervals.count) range\(grant.intervals.count == 1 ? "" : "s") shared with this crew only.")
                        if let updatedAt = grant.updatedAt {
                            CrewMutedText(text: "Updated \(CrewDate.displayDateTime(updatedAt))")
                        }
                    } else {
                        Text("Not sharing")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        CrewMutedText(text: "Manual ranges stay private until you opt in. Personal calendar sync is never shared with this crew.")
                    }
                } else {
                    CrewMutedText(text: "Availability hasn't loaded yet.")
                }
                NavigationLink(value: CrewRoute.availability(crewId)) {
                    Text(grant.map(CrewLogic.hasOptedIn) == true ? "Edit ranges" : "Opt in with manual ranges")
                        .buttonFace(Theme.sun)
                }
                .accessibilityLabel(grant.map(CrewLogic.hasOptedIn) == true ? "Edit availability ranges" : "Opt in with manual ranges")
            }
        }
    }

    private func plansSection(_ crew: Crew) -> some View {
        let upcoming = CrewLogic.upcomingPlans(in: crew, now: Date())
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                CrewEyebrow(text: "Upcoming plans")
                Spacer()
            }
            NavigationLink(value: CrewRoute.compose(crewId)) {
                Text(CrewLogic.canCreatePlan(crew, userId: app.userId) ? "Find a time" : "See overlap")
                    .buttonFace()
            }
            .accessibilityLabel(CrewLogic.canCreatePlan(crew, userId: app.userId) ? "Find a time" : "See overlap")

            if upcoming.isEmpty {
                CrewEmptyState(
                    title: "No upcoming plans",
                    detail: CrewLogic.canCreatePlan(crew, userId: app.userId)
                        ? "Confirm a poll or pick a time. Plans stay empty until someone actually schedules one."
                        : "Confirmed plans will land here after the host locks a poll."
                )
            } else {
                ForEach(upcoming) { plan in
                    NavigationLink(value: CrewRoute.plan(crewId, plan.id)) {
                        CrewPlanRow(plan: plan)
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }

            let leftover = crew.plans.filter { plan in
                !upcoming.contains(where: { $0.id == plan.id })
                    && !CrewLogic.openPolls(in: crew, now: Date()).contains(where: { $0.id == plan.id })
            }
            if !leftover.isEmpty {
                CrewEyebrow(text: "Earlier plans")
                ForEach(leftover) { plan in
                    NavigationLink(value: CrewRoute.plan(crewId, plan.id)) {
                        CrewPlanRow(plan: plan)
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }
        }
    }

    @MainActor
    private func load(showSpinner: Bool) async {
        if showSpinner { isLoading = true }
        do {
            async let crewTask = CrewAPI.get(api: app.api, id: crewId)
            async let grantTask = CrewAPI.availability(api: app.api, crewId: crewId)
            let loadedCrew = try await crewTask
            let loadedGrant = try await grantTask
            crew = loadedCrew
            grant = loadedGrant
            errorMessage = nil
            staleMessage = nil
            isLoading = false
        } catch {
            let failure = CrewFailure.from(error)
            isLoading = false
            if failure.accessRevoked {
                errorMessage = failure.message
                crew = nil
                grant = nil
                return
            }
            if crew != nil {
                staleMessage = "Couldn't refresh. Showing the last loaded crew. \(failure.message)"
            } else {
                errorMessage = failure.message
            }
        }
    }

    @MainActor
    private func createInvite() async {
        isWorking = true
        actionMessage = nil
        do {
            let invite = try await CrewAPI.createInvite(api: app.api, crewId: crewId)
            Haptics.success()
            createdInvite = invite
            showInviteSheet = true
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func revokeInvite(_ invite: InviteInfo) async {
        confirmRevokeInvite = nil
        isWorking = true
        actionMessage = nil
        do {
            _ = try await CrewAPI.revokeInvite(api: app.api, crewId: crewId, inviteId: invite.id)
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func leave() async {
        isWorking = true
        actionMessage = nil
        do {
            _ = try await CrewAPI.leave(api: app.api, crewId: crewId)
            isWorking = false
            app.invalidate()
            onAccessRevoked()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }
}

private struct CrewPollPreview: View {
    let plan: Plan

    var body: some View {
        CrewCard {
            HStack {
                Text(pollTitle)
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.ink)
                Spacer()
                CrewStatusChip(text: "Crew poll")
            }
            CrewMutedText(text: CrewDate.displayRange(start: plan.start, end: plan.end))
            ForEach(plan.options) { option in
                CrewPollOptionRow(
                    label: option.label,
                    votes: option.votes,
                    selected: plan.myVoteId == option.id
                )
            }
            CrewMutedText(text: "Open the poll to vote. Voting does not RSVP you.")
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens poll")
    }

    private var pollTitle: String {
        if let first = plan.options.first?.label, plan.options.count == 1 {
            return first
        }
        return "What's the plan?"
    }
}

private struct CrewPlanRow: View {
    let plan: Plan

    var body: some View {
        CrewCard {
            HStack {
                Text(stateLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.plum)
                Spacer()
                if plan.goingCount > 0 {
                    CrewStatusChip(text: "\(plan.goingCount) going")
                } else if plan.freeCount >= 2 {
                    Text("\(plan.freeCount) free")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            Text(CrewDate.displayRange(start: plan.start, end: plan.end))
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
            if let selected = CrewLogic.selectedOption(in: plan) {
                CrewMutedText(text: selected.label)
            }
            CrewMutedText(text: CrewLogic.participationSummary(in: plan))
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens plan")
    }

    private var stateLabel: String {
        switch CrewLogic.planState(plan) {
        case .poll: return planHasClosed ? "Poll closed" : "Open poll"
        case .confirmed: return "Confirmed"
        case nil: return plan.state
        }
    }

    private var planHasClosed: Bool {
        CrewLogic.planHasStarted(plan, now: Date())
    }
}

struct CrewInviteTokenSheet: View {
    let invite: CreatedInvite
    var onDone: () -> Void

    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                CrewTitle(text: "Copy this invite", size: .title)
                CrewMutedText(text: "This token is shown once. Detour stores only a digest after this. It expires \(CrewDate.displayDateTime(invite.expiresAt)).")
                Text(invite.token)
                    .font(.body.monospaced())
                    .foregroundStyle(Theme.ink)
                    .textSelection(.enabled)
                    .padding(CrewChrome.margin)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .accessibilityLabel("Invite token")
                CrewPrimaryButton(title: copied ? "Copied" : "Copy token") {
                    UIPasteboard.general.string = invite.token
                    copied = true
                }
                CrewSecondaryButton(title: "Done", action: onDone)
                Spacer()
            }
            .padding(CrewChrome.margin)
            .crewScreen(inSheet: true)
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
    }
}
