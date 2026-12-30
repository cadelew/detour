import SwiftUI

/// Compact Debug simulator login. Age affirmation is required; persona switching stays secondary.
struct PersonaGateView: View {
    @Environment(AppModel.self) private var app
    @Binding var adult: Bool
    @Binding var persona: Persona
    var busy: Bool
    var error: String?
    var onBack: () -> Void
    var onStart: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                HStack {
                    Button("Back", action: onBack)
                        .font(Theme.body(.headline))
                        .foregroundStyle(Theme.forest)
                        .frame(minHeight: Theme.target)
                    Spacer()
                    DetourWordmark()
                }

                Text("Sign in")
                    .font(Theme.display())
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)

                Text("This local build uses a Debug simulator persona and a real API session.")
                    .font(Theme.body())
                    .foregroundStyle(Theme.inkSoft)

                healthBlock

                if let cleanup = app.cleanupWarning {
                    StatusBanner(kind: .warning, text: cleanup)
                }
                if let error {
                    StatusBanner(kind: .failure, text: error)
                }

                Toggle(isOn: $adult) {
                    Text("I am 18 or older")
                        .font(Theme.body())
                        .foregroundStyle(Theme.ink)
                }
                .tint(Theme.forest)
                .frame(minHeight: Theme.target)
                .accessibilityIdentifier("age-toggle")
                .accessibilityHint("Required before a persona session can start")

                Button(busy ? "Signing in…" : "Continue as \(persona.displayName)") {
                    onStart()
                }
                .buttonStyle(PrimaryButtonStyle(enabled: canStart))
                .disabled(!canStart || busy)
                .accessibilityIdentifier("get-started")
                .accessibilityHint("Creates a real local session for the selected persona")

                VStack(alignment: .leading, spacing: Theme.rhythm) {
                    Text("Switch persona")
                        .font(Theme.body(.footnote).weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                    HStack(spacing: Theme.rhythm) {
                        ForEach(Persona.allCases) { option in
                            Button(option.displayName) {
                                persona = option
                            }
                            .font(Theme.body(.subheadline).weight(.semibold))
                            .foregroundStyle(persona == option ? Theme.forest : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: Theme.target)
                            .background(persona == option ? Theme.lime : Theme.canvasMuted)
                            .clipShape(Capsule())
                            .accessibilityIdentifier("persona-\(option.rawValue)")
                            .accessibilityAddTraits(persona == option ? [.isSelected, .isButton] : .isButton)
                        }
                    }
                }

                Text("Tokens stay in memory for this launch. Closing the app signs you out.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }
            .padding(Theme.margin)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .task {
            await app.refreshHealth()
        }
    }

    @ViewBuilder
    private var healthBlock: some View {
        if let health = app.health, health.ok {
            StatusBanner(kind: .info, text: "Local API is ready (\(health.database)).")
        } else if app.health == nil && app.lastError == nil {
            HStack(spacing: Theme.rhythm) {
                ProgressView().tint(Theme.forest)
                Text("Checking the local API…")
                    .font(Theme.body(.callout))
                    .foregroundStyle(Theme.inkSoft)
            }
            .frame(minHeight: Theme.target)
        } else {
            RetryPanel(
                title: "Local API unavailable",
                message: app.lastError ?? "Start the server on 127.0.0.1:8787 and try again.",
                retry: { Task { await app.refreshHealth() } }
            )
        }
    }

    private var canStart: Bool {
        adult && app.health?.ok == true
    }
}
