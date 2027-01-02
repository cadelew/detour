import SwiftUI

/// Change the name people find you by. Nothing else on the profile moves.
struct UsernameSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var canSave: Bool {
        FriendsLogic.isValidUsername(name) && name != app.profile.handle && !isSaving
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                CrewTitle(text: "Pick a username", size: .title)
                CrewField(title: "Username", text: $name, prompt: "username")
                    .submitLabel(.done)
                    .onSubmit { Task { await save() } }
                if let message = errorMessage ?? FriendsLogic.usernameError(name) {
                    Text(message)
                        .font(Theme.body(.subheadline))
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                CrewPrimaryButton(title: isSaving ? "Saving…" : "Save", enabled: canSave) {
                    Task { await save() }
                }
                Spacer()
            }
            .padding(CrewChrome.margin)
            .crewScreen(inSheet: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSaving)
        .onAppear {
            // The automatic name isn't worth editing.
            name = FriendsLogic.isGuest(app.profile.handle) ? "" : app.profile.handle
        }
        .onChange(of: name) { _, typed in
            let cleaned = FriendsSearch.cleaned(typed)
            if cleaned != typed { name = cleaned }
            errorMessage = nil
        }
    }

    private func save() async {
        guard canSave else { return }
        var profile = app.profile
        profile.handle = name
        isSaving = true
        defer { isSaving = false }
        do {
            try await app.saveProfile(profile)
            Haptics.success()
            dismiss()
        } catch {
            Haptics.failure()
            errorMessage = (error as? APIError)?.code == "handle_taken"
                ? "That username is taken."
                : CrewFailure.from(error).message
        }
    }
}
