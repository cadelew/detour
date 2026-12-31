import SwiftUI
import UIKit

struct CrewDirectoryView: View {
    @Environment(AppModel.self) private var app
    @Binding var path: [CrewRoute]

    @State private var crews: [Crew] = []
    @State private var isLoading = true
    @State private var hasLoaded = false
    @State private var errorMessage: String?
    @State private var staleMessage: String?
    @State private var showCreate = false
    @State private var showJoin = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                actions
                content
            }
            .padding(CrewChrome.margin)
        }
        .crewScreen()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(showSpinner: false) }
        .task(id: "\(app.userId)-\(app.revision)") { await load(showSpinner: !hasLoaded) }
        .sheet(isPresented: $showCreate) {
            CrewCreateSheet { crew in
                showCreate = false
                app.invalidate()
                path.append(.hub(crew.id))
            }
        }
        .sheet(isPresented: $showJoin) {
            CrewJoinSheet { crew in
                showJoin = false
                app.invalidate()
                path.append(.hub(crew.id))
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetourWordmark()
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The usual")
                        .font(Theme.title(.largeTitle))
                        .foregroundStyle(Theme.ink)
                    LimeHighlight(text: "suspects.")
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                PokeableAlien(alien: .noodle, height: 104)
            }
            CrewMutedText(text: "Your friends have aliens from the same planet. Show them Earth together. Your free time stays private until you opt in.")
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            CrewPrimaryButton(title: "Create a crew") { showCreate = true }
            CrewSecondaryButton(title: "Join with an invite") { showJoin = true }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && !hasLoaded {
            CrewLoadingState(label: "Loading crews")
        } else if let errorMessage, crews.isEmpty {
            CrewBanner(text: errorMessage) {
                Task { await load(showSpinner: true) }
            }
        } else if crews.isEmpty {
            CrewEmptyState(
                title: "No crew yet",
                detail: "Find the others from your alien's planet: start a crew with people you actually hang out with, or paste an invite. Detour will not invent friends or plans."
            )
        } else {
            VStack(alignment: .leading, spacing: 12) {
                if let staleMessage {
                    CrewBanner(text: staleMessage) {
                        Task { await load(showSpinner: false) }
                    }
                }
                CrewEyebrow(text: "\(crews.count) crew\(crews.count == 1 ? "" : "s")")
                ForEach(crews) { crew in
                    NavigationLink(value: CrewRoute.hub(crew.id)) {
                        CrewDirectoryRow(crew: crew, userId: app.userId)
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }
        }
    }

    @MainActor
    private func load(showSpinner: Bool) async {
        if showSpinner { isLoading = true }
        errorMessage = nil
        do {
            let response = try await CrewAPI.list(api: app.api)
            crews = response.crews
            hasLoaded = true
            staleMessage = nil
            isLoading = false
        } catch {
            let failure = CrewFailure.from(error)
            isLoading = false
            if hasLoaded && !crews.isEmpty {
                staleMessage = "Couldn't refresh. Showing the last loaded crews. \(failure.message)"
            } else {
                errorMessage = failure.message
            }
        }
    }
}

enum CrewRoute: Hashable {
    case hub(String)
    case den(String)
    case plan(String, String)
    case availability(String)
    case compose(String)
}

private struct CrewDirectoryRow: View {
    let crew: Crew
    let userId: String

    var body: some View {
        CrewCard {
            HStack(alignment: .center, spacing: 12) {
                CrewMemberStack(members: crew.members)
                Spacer(minLength: 8)
                if CrewLogic.isOwner(crew, userId: userId) {
                    CrewStatusChip(text: "Host")
                }
            }
            Text(crew.name)
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
            CrewMutedText(text: memberLine)
            if let poll = CrewLogic.openPolls(in: crew, now: Date()).first {
                CrewMutedText(text: pollLine(poll))
            } else if let next = CrewLogic.upcomingPlans(in: crew, now: Date()).first ?? crew.plans.first {
                CrewMutedText(text: nextPlanLine(next))
            } else {
                CrewMutedText(text: "No plans yet")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens crew hub")
    }

    private var memberLine: String {
        let count = crew.members.count
        let handles = crew.members.prefix(3).map(\.handle).joined(separator: ", ")
        let extra = count > 3 ? " +\(count - 3)" : ""
        return "\(count) member\(count == 1 ? "" : "s") · \(handles)\(extra)"
    }

    private func pollLine(_ plan: Plan) -> String {
        "Open poll · \(CrewDate.displayRange(start: plan.start, end: plan.end))"
    }

    private func nextPlanLine(_ plan: Plan) -> String {
        let when = CrewDate.displayRange(start: plan.start, end: plan.end)
        switch CrewLogic.planState(plan) {
        case .poll: return "Open poll · \(when)"
        case .confirmed: return "Confirmed · \(when)"
        case nil: return when
        }
    }
}

struct CrewCreateSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var onCreated: (Crew) -> Void

    @State private var name = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                CrewTitle(text: "Name the crew", size: .title)
                CrewMutedText(text: "Keep it short. You can invite people after it exists.")
                CrewField(title: "Crew name", text: $name, prompt: "Sunday walkers")
                if let errorMessage {
                    CrewBanner(text: errorMessage)
                }
                CrewPrimaryButton(
                    title: isSaving ? "Creating…" : "Create crew",
                    enabled: CrewLogic.validatedCrewName(name) != nil && !isSaving
                ) {
                    Task { await create() }
                }
                Spacer()
            }
            .padding(CrewChrome.margin)
            .crewScreen(inSheet: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @MainActor
    private func create() async {
        guard let valid = CrewLogic.validatedCrewName(name) else { return }
        isSaving = true
        errorMessage = nil
        do {
            let crew = try await CrewAPI.create(api: app.api, name: valid)
            Haptics.success()
            isSaving = false
            onCreated(crew)
        } catch {
            isSaving = false
            errorMessage = CrewFailure.from(error).message
        }
    }
}

struct CrewJoinSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var onJoined: (Crew) -> Void

    @State private var token = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                CrewTitle(text: "Join a crew", size: .title)
                CrewMutedText(text: "Paste the invite token. It works once and expires after 24 hours.")
                CrewField(title: "Invite token", text: $token, prompt: "Paste token")
                CrewSecondaryButton(title: "Paste from clipboard") {
                    if let pasted = UIPasteboard.general.string {
                        token = pasted
                    }
                }
                if let errorMessage {
                    CrewBanner(text: errorMessage)
                }
                CrewPrimaryButton(
                    title: isSaving ? "Joining…" : "Redeem invite",
                    enabled: CrewLogic.validatedInviteToken(token) != nil && !isSaving
                ) {
                    Task { await redeem() }
                }
                Spacer()
            }
            .padding(CrewChrome.margin)
            .crewScreen(inSheet: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @MainActor
    private func redeem() async {
        guard let valid = CrewLogic.validatedInviteToken(token) else { return }
        isSaving = true
        errorMessage = nil
        do {
            let crew = try await CrewAPI.redeem(api: app.api, token: valid)
            isSaving = false
            onJoined(crew)
        } catch {
            isSaving = false
            errorMessage = CrewFailure.from(error).message
        }
    }
}
