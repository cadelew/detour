import SwiftUI

/// Email codes through Supabase. Without it configured, every option opens the one local demo account.
struct SignInView: View {
    @Environment(AppModel.self) private var app
    var busy: Bool
    var error: String?
    var onBack: () -> Void
    var onSignIn: () -> Void

    @State private var askingContact = false
    @State private var contact = ""
    @State private var code = ""
    @State private var sentTo: String?
    @State private var notice: String?
    @FocusState private var contactFocused: Bool

    var body: some View {
        Group {
            if let email = sentTo {
                codeScreen(email)
            } else {
                options
            }
        }
        .background(WallView())
        .task {
            await app.refreshHealth()
        }
    }

    private var options: some View {
        ScrollView {
            VStack(spacing: Theme.rhythm * 2) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.plum)
                            .frame(width: Theme.target, height: Theme.target)
                    }
                    .accessibilityLabel("Back")
                    Spacer()
                }

                PokeableAlien(companion: app.companion, height: 220)

                Text("Sign in")
                    .font(Theme.display())
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)

                if let cleanup = app.cleanupWarning {
                    StatusBanner(kind: .warning, text: cleanup)
                }
                if let error {
                    StatusBanner(kind: .failure, text: error)
                }
                if app.health?.ok != true && app.lastError != nil {
                    RetryPanel(title: "Can't connect", message: "Check your connection and try again.", retry: { Task { await app.refreshHealth() } })
                }

                if let notice {
                    StatusBanner(kind: .warning, text: notice)
                }

                VStack(spacing: 12) {
                    option("Sign in with Apple", fill: .black, text: .white, identifier: "sign-in-apple", action: provider) {
                        Image(systemName: "apple.logo")
                    }
                    option("Sign in with Google", identifier: "sign-in-google", action: provider) {
                        Text("G").fontWeight(.heavy).foregroundStyle(Color(denHex: 0x4285F4))
                    }
                    if askingContact {
                        field(real ? "Email" : "Email or phone number", text: $contact, keyboard: .emailAddress, identifier: "sign-in-contact")
                            .onSubmit { if hasContact { submitContact() } }
                        Button("Continue", action: submitContact)
                            .buttonStyle(PrimaryButtonStyle(enabled: hasContact))
                            .disabled(!hasContact)
                            .accessibilityIdentifier("sign-in-contact-continue")
                    } else {
                        option(real ? "Sign in with email" : "Sign in with email or phone", identifier: "sign-in-email", action: {
                            askingContact = true
                            contactFocused = true
                        }) {
                            Image(systemName: "envelope.fill")
                        }
                    }
                }
                .disabled(busy || app.health?.ok != true)

                if busy {
                    ProgressView().tint(Theme.plum).accessibilityLabel("Signing in")
                }

                Text("By continuing, you confirm you're 18 or older.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
            }
            .padding(Theme.margin)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// Its own screen once the email is on its way.
    private func codeScreen(_ email: String) -> some View {
        ScrollView {
            VStack(spacing: Theme.rhythm * 2) {
                HStack {
                    Button(action: leaveCodeScreen) {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.plum)
                            .frame(width: Theme.target, height: Theme.target)
                    }
                    .accessibilityLabel("Back")
                    Spacer()
                }

                PokeableAlien(companion: app.companion, height: 180)

                Text("Enter your code")
                    .font(Theme.display())
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)

                Text(email)
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.plum)

                if let error = app.lastError {
                    StatusBanner(kind: .failure, text: error)
                }

                field("Code", text: $code, keyboard: .numberPad, identifier: "sign-in-code")
                    .multilineTextAlignment(.center)
                    .font(Theme.display(.title))

                Button("Continue") { verify(email) }
                    .buttonStyle(PrimaryButtonStyle(enabled: code.count >= 6 && !busy))
                    .disabled(code.count < 6 || busy)
                    .accessibilityIdentifier("sign-in-code-continue")

                Button("Send again") { submitContact() }
                    .font(Theme.body(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.plum)
                    .frame(minHeight: Theme.target)
                    .disabled(busy)

                if busy {
                    ProgressView().tint(Theme.plum).accessibilityLabel("Signing in")
                }
            }
            .padding(Theme.margin)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { contactFocused = true }
    }

    private func leaveCodeScreen() {
        sentTo = nil
        code = ""
    }

    private var real: Bool { app.supabase != nil }

    private var email: String { contact.trimmingCharacters(in: .whitespaces) }

    private var hasContact: Bool {
        real ? email.contains("@") : !email.isEmpty
    }

    private func provider() {
        if real {
            notice = "Not available yet. Use email."
        } else {
            onSignIn()
        }
    }

    private func submitContact() {
        guard real else { return onSignIn() }
        let address = email
        Task {
            do {
                try await app.sendSignInCode(to: address)
                sentTo = address
                notice = nil
            } catch {}
        }
    }

    private func verify(_ email: String) {
        app.onboardingDraft.adultAffirmed = true
        // Failures show through app.lastError.
        Task { try? await app.signIn(email: email, code: code) }
    }

    private func field(_ prompt: String, text: Binding<String>, keyboard: UIKeyboardType, identifier: String) -> some View {
        TextField(prompt, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(keyboard)
            .textContentType(keyboard == .numberPad ? .oneTimeCode : .emailAddress)
            .focused($contactFocused)
            .padding(.horizontal, Theme.margin)
            .frame(minHeight: 56)
            .background(.white, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .accessibilityIdentifier(identifier)
    }

    private func option<Mark: View>(
        _ title: String,
        fill: Color = .white,
        text: Color = Theme.ink,
        identifier: String,
        action: @escaping () -> Void,
        @ViewBuilder mark: () -> Mark
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                mark().frame(width: 24)
                Text(title)
            }
            .font(Theme.body(.headline))
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(fill, in: Capsule())
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}
