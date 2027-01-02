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
    @State private var removingMember: Member?
    @State private var isWorking = false
    @State private var showPaywall = false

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
        .task(id: "\(app.userId)-\(app.revision)") { await load(showSpinner: crew == nil) }
        .fullScreenCover(isPresented: $showPaywall) {
            DetourPaywall()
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
            "Remove \(removingMember?.handle ?? "member")?",
            isPresented: Binding(
                get: { removingMember != nil },
                set: { if !$0 { removingMember = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove from crew", role: .destructive) {
                if let member = removingMember {
                    Task { await remove(member) }
                }
            }
            Button("Cancel", role: .cancel) { removingMember = nil }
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
            Text("Anyone holding this code will no longer be able to join.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && crew == nil {
            VStack(alignment: .leading, spacing: 20) {
                SkeletonCard(height: 96)
                SkeletonCard(height: 200)
                SkeletonRows(count: 2, height: 52)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading crew")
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
            header(crew).entrance(0)
            membersSection(crew).entrance(1)
            availabilitySection.entrance(2)
            if CrewLogic.canCreatePlan(crew, userId: app.userId) {
                NavigationLink(value: CrewRoute.compose(crewId)) {
                    Text("Make a plan").buttonFace()
                }
                .buttonStyle(SquishButtonStyle())
                .entrance(3)
            }
            pollsSection(crew).entrance(4)
            plansSection(crew)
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
            CrewHeadline(text: crew.name)
            CrewMemberStack(members: crew.members, limit: 5)
        }
    }

    private func membersSection(_ crew: Crew) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CrewEyebrow(text: "Members")
                Text(CrewLogic.memberCountText(crew))
                    .font(Theme.body(.caption).weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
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
                                    .font(Theme.body(.body).weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                if let line = memberLine(member, in: crew) {
                                    Text(line)
                                        .font(Theme.body(.caption))
                                        .foregroundStyle(Theme.inkSoft)
                                }
                            }
                            Spacer()
                            if member.id != app.userId {
                                Menu {
                                    // The sheet holds both reporting and blocking.
                                    Button("Report or block") { safetyMember = member }
                                    if CrewLogic.isOwner(crew, userId: app.userId) {
                                        Button("Remove from crew", role: .destructive) { removingMember = member }
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(Theme.body(.body).weight(.bold))
                                        .foregroundStyle(Theme.plum)
                                        .frame(minWidth: CrewChrome.target, minHeight: CrewChrome.target)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("Options for \(member.handle)")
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

    @ViewBuilder
    private func pollsSection(_ crew: Crew) -> some View {
        let polls = CrewLogic.openPolls(in: crew, now: Date())
        if !polls.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                CrewEyebrow(text: "Polls")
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
            if CrewLogic.isFull(crew) {
                // A Pro crew is already as big as crews get.
                let upgradable = !crew.pro && PaywallStore.isOpen
                CrewSecondaryButton(title: "Crew is full", enabled: upgradable) {
                    showPaywall = true
                }
            } else {
                CrewSecondaryButton(title: isWorking ? "Working…" : "Create invite", enabled: !isWorking) {
                    Task { await createInvite() }
                }
            }
            ForEach(crew.invites) { invite in
                CrewCard {
                    Text("Invite")
                        .font(Theme.body(.body).weight(.semibold))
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

    private var availabilitySection: some View {
        NavigationLink(value: CrewRoute.availability(crewId)) {
            Text(grant.map(CrewLogic.hasOptedIn) == true ? "Edit your free times" : "When are you free?")
                .buttonFace(Theme.sun)
        }
        .buttonStyle(SquishButtonStyle())
    }

    @ViewBuilder
    private func plansSection(_ crew: Crew) -> some View {
        let upcoming = CrewLogic.upcomingPlans(in: crew, now: Date())
        let leftover = crew.plans.filter { plan in
            !upcoming.contains(where: { $0.id == plan.id })
                && !CrewLogic.openPolls(in: crew, now: Date()).contains(where: { $0.id == plan.id })
        }
        if !upcoming.isEmpty {
            planList("Upcoming plans", upcoming)
        }
        if !leftover.isEmpty {
            planList("Earlier plans", leftover)
        }
    }

    private func planList(_ title: String, _ plans: [Plan]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: title)
            ForEach(plans) { plan in
                NavigationLink(value: CrewRoute.plan(crewId, plan.id)) {
                    CrewPlanRow(plan: plan)
                }
                .buttonStyle(SquishButtonStyle())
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
    private func remove(_ member: Member) async {
        isWorking = true
        actionMessage = nil
        defer { isWorking = false }
        do {
            _ = try await CrewAPI.removeMember(api: app.api, crewId: crewId, userId: member.id)
            app.invalidate()
        } catch {
            actionMessage = CrewFailure.from(error).message
        }
    }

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
                    .font(Theme.body(.caption).weight(.semibold))
                    .foregroundStyle(Theme.plum)
                Spacer()
                if plan.goingCount > 0 {
                    CrewStatusChip(text: "\(plan.goingCount) going")
                } else if plan.freeCount >= 2 {
                    Text("\(plan.freeCount) free")
                        .font(Theme.body(.caption))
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

    @State private var copies = 0
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CrewTitle(text: "Invite code", size: .title)
                    CrewMutedText(text: "This invite code is shown once. Detour stores only a digest after this. It expires \(CrewDate.displayDateTime(invite.expiresAt)).")
                    Text(invite.token)
                        .font(Theme.body(.body).monospaced())
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .padding(CrewChrome.margin)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        .accessibilityLabel("Invite code")
                    ShareLink(item: invite.token) {
                        Label("Share invite code", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button {
                        UIPasteboard.general.string = invite.token
                        Haptics.success()
                        AccessibilityNotification.Announcement("Copied").post()
                        copied = true
                        copies += 1
                    } label: {
                        Label(copied ? "Copied" : "Copy invite code", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    CrewSecondaryButton(title: "Done", action: onDone)
                }
                .padding(CrewChrome.margin)
            }
            .crewScreen(inSheet: true)
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
        .task(id: copies) {
            guard copies > 0 else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
        }
    }
}
