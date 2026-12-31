import SwiftUI

struct SettingsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var localError: String?

    var body: some View {
        NavigationStack {
            EditorialScreen {
                DetourWordmark()
                Text("Profile")
                    .font(Theme.display())
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)

                profileCard

                if let error = localError ?? app.lastError {
                    StatusBanner(kind: .failure, text: error)
                }
                if let cleanup = app.cleanupWarning {
                    StatusBanner(kind: .warning, text: cleanup)
                }

                if app.companion != nil {
                    CompanionCard()
                }

                NavigationLink {
                    ProfileEditorView()
                } label: {
                    settingsRow(title: "Edit profile", subtitle: "Handle, interests, time, budget, and radius")
                }

                VStack(alignment: .leading, spacing: Theme.rhythm) {
                    FieldLabel(text: "Onboarding")
                    Text("Replay a route without resetting this account. Cancel leaves your saved preferences intact.")
                        .font(Theme.body(.callout))
                        .foregroundStyle(Theme.inkSoft)
                    Button("Replay guided") {
                        app.beginReplay(.guided)
                        dismiss()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("replay-guided")
                    Button("Replay quick") {
                        app.beginReplay(.quick)
                        dismiss()
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("replay-quick")
                }

                VStack(alignment: .leading, spacing: Theme.rhythm) {
                    FieldLabel(text: "Calendar")
                    Text("Optional. Detour reads calendars already on this iPhone only after you connect. Refresh never asks for permission.")
                        .font(Theme.body(.callout))
                        .foregroundStyle(Theme.inkSoft)
                    CalendarControlsView()
                }

                VStack(alignment: .leading, spacing: Theme.rhythm) {
                    FieldLabel(text: "Session")
                    Text(sessionCopy)
                        .font(Theme.body(.callout))
                        .foregroundStyle(Theme.inkSoft)
                    Button("Switch account") {
                        Task {
                            await app.switchAccount()
                            dismiss()
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(app.isBusy)
                    .accessibilityHint("Signs out and returns to the welcome screen")

                    Button("Sign out") {
                        Task {
                            await app.signOut()
                            dismiss()
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(app.isBusy)
                }

                VStack(alignment: .leading, spacing: Theme.rhythm) {
                    FieldLabel(text: "Account")
                    Text("Deletion removes this user, sessions, personal data, owned crews, and memberships on the server. Local photos for this account are purged on device.")
                        .font(Theme.body(.callout))
                        .foregroundStyle(Theme.inkSoft)
                    Button(deleting ? "Deleting…" : "Delete account") {
                        confirmDelete = true
                    }
                    .buttonStyle(DestructiveButtonStyle())
                    .disabled(deleting || app.isBusy)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .frame(minHeight: Theme.target)
                }
            }
            .confirmationDialog(
                "Delete this account?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete account", role: .destructive) {
                    Task { await deleteAccount() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This cannot be undone. Signing in as the same persona later creates a new account.")
            }
        }
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            Text("@\(app.profile.handle)")
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.plum)
            Text(app.profile.interests.map(\.capitalized).joined(separator: " · "))
                .font(Theme.body())
                .foregroundStyle(Theme.ink)
            Divider().overlay(Theme.divider)
            labeled("Mode", app.profile.isPortableOrigin ? "Anywhere" : app.profile.origin.capitalized)
            labeled("Window", "\(app.profile.minutes) minutes")
            labeled("Budget", budgetText)
            labeled("Radius", "\(app.profile.radiusM) m")
            labeled("Step-free", app.profile.stepFree ? "Required" : "Not required")
            if let persona = app.persona {
                labeled("Persona", persona.displayName)
            }
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var budgetText: String {
        if app.profile.budgetCents == 0 { return "Free only" }
        return String(format: "$%.2f", Double(app.profile.budgetCents) / 100)
    }

    private var sessionCopy: String {
        if let expiry = app.sessionExpiresAt {
            return "In-memory session until \(DeviceTime.displayTime(expiry)). Closing the app also signs you out."
        }
        return "This session lives in memory only."
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(Theme.body(.callout))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(Theme.body(.callout).weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .frame(minHeight: 28)
    }

    private func settingsRow(title: String, subtitle: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.plum)
                Text(subtitle)
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.plum)
                .accessibilityHidden(true)
        }
        .padding(Theme.margin)
        .frame(maxWidth: .infinity, minHeight: Theme.target, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    private func deleteAccount() async {
        localError = nil
        deleting = true
        defer { deleting = false }
        do {
            try await app.deleteAccount()
            dismiss()
        } catch {
            localError = app.lastError ?? error.localizedDescription
        }
    }
}

struct ProfileEditorView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Profile.defaults
    @State private var localError: String?
    @State private var saving = false

    var body: some View {
        ProfileForm(
            draft: $draft,
            title: "Edit profile",
            subtitle: "Saving replaces the full profile on the server, then refreshes open screens. Your saved starting mode stays unless this is a new portable profile.",
            submitTitle: saving ? "Saving…" : "Save changes",
            error: localError,
            saving: saving,
            onSubmit: { Task { await save() } }
        )
        .onAppear {
            draft = app.profile
        }
    }

    private func save() async {
        localError = nil
        let payload = draft.replacingHandleWithNormalized()
        guard payload.isComplete else {
            localError = validationMessage(for: payload)
            return
        }
        saving = true
        defer { saving = false }
        do {
            try await app.saveProfile(payload)
            dismiss()
        } catch {
            localError = error.localizedDescription
        }
    }
}

/// Your alien, and the one thing you can change about it.
private struct CompanionCard: View {
    @Environment(AppModel.self) private var app
    @State private var name = ""

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.margin) {
            PokeableAlien(companion: app.companion, height: 96)
            VStack(alignment: .leading, spacing: 6) {
                Text("Your alien")
                    .font(Theme.body(.subheadline).weight(.bold))
                    .foregroundStyle(Theme.inkSoft)
                TextField("Alien name", text: $name)
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.ink)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .padding(.horizontal, 12)
                    .frame(minHeight: Theme.target)
                    .background(Theme.sky.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: name) { _, newValue in
                        if newValue.count > Companion.nameLimit { name = String(newValue.prefix(Companion.nameLimit)) }
                        app.renameCompanion(name)
                    }
            }
        }
        .padding(.top, 20)
        .paperCard()
        .onAppear { name = app.companion?.name ?? "" }
    }
}
