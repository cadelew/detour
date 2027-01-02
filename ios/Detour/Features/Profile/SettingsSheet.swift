import SwiftUI

/// The Profile page, opened from the top bar: your alien, your account and the app's controls.
struct SettingsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var localError: String?
    @State private var editingUsername = false
    @State private var alienName = ""

    var body: some View {
        NavigationStack {
            EditorialScreen {
                titleBar
                headerCard

                if let error = localError ?? app.lastError {
                    StatusBanner(kind: .failure, text: error)
                }
                if let cleanup = app.cleanupWarning {
                    StatusBanner(kind: .warning, text: cleanup)
                }

                if app.companion != nil {
                    alienSection
                }
                accountSection
                toolsSection

                if BillingSession.shared.isLive {
                    SubscriptionSection()
                }

                supportSection
                sessionSection
                versionFooter
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $editingUsername) {
                UsernameSheet()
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
                Text("This can't be undone. Your data, crews you own and photos on this phone are removed.")
            }
        }
        .tint(Theme.plum)
    }

    private var titleBar: some View {
        HStack {
            Text("Profile")
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.plum)
                    .frame(width: Theme.target, height: Theme.target)
                    .background(.white, in: Circle())
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityLabel("Close")
        }
    }

    private var headerCard: some View {
        HStack(alignment: .bottom, spacing: Theme.margin) {
            PokeableAlien(companion: app.companion, height: 96)
            VStack(alignment: .leading, spacing: 2) {
                if !app.savedFirstName.isEmpty {
                    Text(app.savedFirstName)
                        .font(Theme.title(.title2))
                        .foregroundStyle(Theme.ink)
                }
                Button {
                    editingUsername = true
                } label: {
                    HStack(spacing: 6) {
                        Text("@\(app.profile.handle)")
                            .font(app.savedFirstName.isEmpty ? Theme.title(.title2) : Theme.body(.headline))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "pencil")
                            .font(.footnote.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Theme.plum)
                    .frame(minHeight: Theme.target)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SquishButtonStyle())
                .accessibilityHint("Changes your username")
                .accessibilityIdentifier("settings-username")
                if let xp = app.stats.wallet?.xp {
                    Text(GrowthStage.at(xp: xp).title)
                        .font(Theme.body(.subheadline).weight(.bold))
                        .foregroundStyle(Theme.plum)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Theme.lavender, in: Capsule())
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 20)
        .paperCard()
    }

    private var alienSection: some View {
        ProfileGroup(title: "Your alien") {
            HStack(spacing: 12) {
                ProfileIcon(symbol: "pencil", fill: Theme.sage)
                Text("Name")
                    .font(Theme.body(.body).weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityHidden(true)
                TextField("Alien name", text: $alienName)
                    .font(Theme.body(.body).weight(.semibold))
                    .foregroundStyle(Theme.plum)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .frame(minHeight: Theme.target)
                    .onChange(of: alienName) { _, newValue in
                        if newValue.count > Companion.nameLimit { alienName = String(newValue.prefix(Companion.nameLimit)) }
                        app.renameCompanion(alienName)
                    }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .onAppear { alienName = app.companion?.name ?? "" }
        }
    }

    private var accountSection: some View {
        ProfileGroup(title: "Account") {
            NavigationLink {
                ProfileEditorView()
            } label: {
                ProfileRow(symbol: "slider.horizontal.3", fill: Theme.sky, title: "Quest preferences")
            }
            .buttonStyle(SquishButtonStyle())
            ProfileDivider()
            Button {
                editingUsername = true
            } label: {
                ProfileRow(symbol: "at", fill: Theme.lavender, title: "Username", value: "@\(app.profile.handle)")
            }
            .buttonStyle(SquishButtonStyle())
        }
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            ProfileSectionLabel(title: "Tools")
            StreakReminderCard()
            CalendarControlsView()
        }
    }

    private var supportSection: some View {
        ProfileGroup(title: "Support") {
            NavigationLink {
                LocationPrivacyView()
            } label: {
                ProfileRow(symbol: "location.fill", fill: Theme.peach, title: "Location privacy")
            }
            .buttonStyle(SquishButtonStyle())
            ProfileDivider()
            Button {
                app.beginReplay(.guided)
                dismiss()
            } label: {
                ProfileRow(symbol: "play.fill", fill: Theme.sun, title: "Replay guided")
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("replay-guided")
            ProfileDivider()
            Button {
                app.beginReplay(.quick)
                dismiss()
            } label: {
                ProfileRow(symbol: "forward.fill", fill: Theme.pink, title: "Replay quick")
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("replay-quick")
        }
    }

    private var sessionSection: some View {
        ProfileGroup {
            Button {
                Task {
                    StreakReminder.shared.clear()
                    await app.signOut()
                    dismiss()
                }
            } label: {
                ProfileRow(symbol: "rectangle.portrait.and.arrow.right", fill: Theme.plum, title: "Sign out", chevron: false)
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(app.isBusy)
            ProfileDivider()
            Button {
                confirmDelete = true
            } label: {
                ProfileRow(
                    symbol: "trash.fill",
                    fill: Theme.danger,
                    title: deleting ? "Deleting…" : "Delete account",
                    color: Theme.danger,
                    chevron: false
                )
            }
            .buttonStyle(SquishButtonStyle())
            .disabled(deleting || app.isBusy)
            .opacity(deleting || app.isBusy ? 0.5 : 1)
        }
    }

    private var versionFooter: some View {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return Text("Detour \(version) (\(build))")
            .font(Theme.body(.footnote))
            .foregroundStyle(Theme.inkSoft)
            .frame(maxWidth: .infinity)
    }

    private func deleteAccount() async {
        localError = nil
        deleting = true
        defer { deleting = false }
        do {
            try await app.deleteAccount()
            StreakReminder.shared.clear()
            dismiss()
        } catch {
            localError = app.lastError ?? error.localizedDescription
        }
    }
}

private struct LocationPrivacyView: View {
    var body: some View {
        EditorialScreen(title: "Location privacy") {
            VStack(alignment: .leading, spacing: 12) {
                Text(ExplorePrivacy.appleMapsDisclosure)
                Text(ExplorePrivacy.locationDisclosure)
                Text(ExplorePrivacy.memoryOnlyDisclosure)
            }
            .font(Theme.body())
            .foregroundStyle(Theme.ink)
            .paperCard()
        }
        .navigationBarTitleDisplayMode(.inline)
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
            title: "Quest preferences",
            subtitle: "",
            submitTitle: saving ? "Saving…" : "Save changes",
            error: localError,
            saving: saving,
            showsHandle: false,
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
