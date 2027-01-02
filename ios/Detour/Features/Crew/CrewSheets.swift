import SwiftUI
import UIKit

struct CrewCreateSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var onCreated: (Crew) -> Void

    @State private var name = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var offersPro = false
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CrewTitle(text: "Name the crew", size: .title)
                    CrewField(title: "Crew name", text: $name, prompt: "Sunday walkers")
                    if let errorMessage {
                        CrewBanner(text: errorMessage)
                    }
                    if offersPro && PaywallStore.isOpen {
                        CrewSecondaryButton(title: "Get Detour Pro") { showPaywall = true }
                    }
                    CrewPrimaryButton(
                        title: isSaving ? "Creating…" : "Create crew",
                        enabled: CrewLogic.validatedCrewName(name) != nil && !isSaving
                    ) {
                        Task { await create() }
                    }
                }
                .padding(CrewChrome.margin)
            }
            .crewScreen(inSheet: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .fullScreenCover(isPresented: $showPaywall, onDismiss: {
            errorMessage = nil
            offersPro = false
        }) {
            DetourPaywall()
        }
    }

    @MainActor
    private func create() async {
        guard let valid = CrewLogic.validatedCrewName(name) else { return }
        isSaving = true
        errorMessage = nil
        offersPro = false
        do {
            let crew = try await CrewAPI.create(api: app.api, name: valid)
            Haptics.success()
            isSaving = false
            onCreated(crew)
        } catch {
            isSaving = false
            let failure = CrewFailure.from(error)
            errorMessage = failure.message
            offersPro = failure == .crewLimit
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
    @State private var offersPro = false
    @State private var showPaywall = false
    @State private var joined = false
    @State private var failures = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CrewTitle(text: "Join a crew", size: .title)
                    CrewField(title: "Invite code", text: $token, prompt: "Paste code")
                    CrewSecondaryButton(title: "Paste from clipboard") {
                        if let pasted = UIPasteboard.general.string {
                            token = pasted
                        }
                    }
                    if let errorMessage {
                        CrewBanner(text: errorMessage, buzz: false)
                    }
                    if offersPro && PaywallStore.isOpen {
                        CrewSecondaryButton(title: "Get Detour Pro") { showPaywall = true }
                    }
                    CrewPrimaryButton(
                        title: joined ? "Joined ✓" : isSaving ? "Joining…" : "Redeem invite",
                        enabled: joined || (CrewLogic.validatedInviteToken(token) != nil && !isSaving)
                    ) {
                        guard !joined else { return }
                        Task { await redeem() }
                    }
                    .shake(trigger: failures)
                }
                .padding(CrewChrome.margin)
            }
            .crewScreen(inSheet: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(joined)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .overlay { ConfettiBurst(trigger: joined ? 1 : 0) }
        .interactiveDismissDisabled(joined)
        .fullScreenCover(isPresented: $showPaywall, onDismiss: {
            errorMessage = nil
            offersPro = false
        }) {
            DetourPaywall()
        }
    }

    @MainActor
    private func redeem() async {
        guard let valid = CrewLogic.validatedInviteToken(token) else { return }
        isSaving = true
        errorMessage = nil
        offersPro = false
        do {
            let crew = try await CrewAPI.redeem(api: app.api, token: valid)
            Haptics.success()
            AccessibilityNotification.Announcement("Joined").post()
            joined = true
            // A beat to see it land before the den opens. Still "saving", so it can't be sent twice.
            try? await Task.sleep(for: .seconds(0.8))
            onJoined(crew)
        } catch {
            isSaving = false
            let failure = CrewFailure.from(error)
            errorMessage = failure == .crewLimit ? CrewFailure.joinLimitMessage : failure.message
            offersPro = failure == .crewLimit
            Haptics.failure()
            failures += 1
        }
    }
}

/// The two ways into a crew, shown when you tap the landing pad.
struct CrewAddButtons: View {
    let limits: CrewLimits?
    var onCreate: () -> Void
    var onJoin: () -> Void

    @State private var showPaywall = false
    @State private var showLimit = false

    var body: some View {
        let state = CrewLogic.addState(limits)
        VStack(spacing: 10) {
            Button {
                if state != .locked {
                    onCreate()
                } else if PaywallStore.isOpen {
                    showPaywall = true
                } else {
                    showLimit = true
                }
            } label: {
                HStack(spacing: 8) {
                    if state == .locked {
                        Image(systemName: "lock.fill")
                            .font(Theme.body(.footnote).weight(.bold))
                            .accessibilityHidden(true)
                    }
                    Text("New crew")
                }
            }
            .buttonStyle(PrimaryButtonStyle(enabled: state != .maxed))
            .disabled(state == .maxed)
            .accessibilityLabel(state == .locked ? "New crew, locked" : "New crew")
            CrewSecondaryButton(title: "Join a crew", enabled: state != .maxed, action: onJoin)
            if state == .maxed {
                CrewMutedText(text: CrewFailure.crewMax.message)
            } else if state == .locked && showLimit {
                CrewMutedText(text: CrewFailure.crewLimit.message)
            }
        }
        .fullScreenCover(isPresented: $showPaywall) {
            DetourPaywall()
        }
    }
}
