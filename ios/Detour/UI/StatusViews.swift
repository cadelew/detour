import SwiftUI

struct StatusBanner: View {
    enum Kind {
        case info, warning, failure
    }

    var kind: Kind
    var text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What was last called out, so a redraw or a return to the page stays quiet.
    @State private var announced: String?

    var body: some View {
        Text(text)
            .font(Theme.body(.callout))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.margin)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .accessibilityAddTraits(.isStaticText)
            .entrance()
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            .onChange(of: text, initial: true) { announce() }
            .onChange(of: kind) { announce() }
    }

    private func announce() {
        let key = "\(kind) \(text)"
        guard kind != .info, announced != key else { return }
        announced = key
        if kind == .failure { Haptics.failure() } else { Haptics.warning() }
        AccessibilityNotification.Announcement(text).post()
    }

    private var foreground: Color {
        switch kind {
        case .info: return Theme.plum
        case .warning: return Theme.ink
        case .failure: return Theme.canvas
        }
    }

    private var background: Color {
        switch kind {
        case .info: return Color.white
        case .warning: return Theme.sun
        case .failure: return Theme.danger
        }
    }
}

struct RetryPanel: View {
    var title: String
    var message: String
    var retryTitle: String = "Try again"
    var retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            Text(title)
                .font(Theme.title(.title2))
                .foregroundStyle(Theme.plum)
            Text(message)
                .font(Theme.body())
                .foregroundStyle(Theme.ink)
            Button(retryTitle, action: retry)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityHint("Retries the last request")
        }
        .paperCard()
    }
}

struct FieldLabel: View {
    var text: String

    var body: some View {
        Text(text)
            .font(Theme.body(.subheadline).weight(.semibold))
            .foregroundStyle(Theme.plum)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EditorialField: View {
    var title: String
    @Binding var text: String
    var prompt: String
    var autocapitalization: TextInputAutocapitalization = .never

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            FieldLabel(text: title)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled()
                .font(Theme.body())
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, Theme.margin)
                .frame(minHeight: Theme.target)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .accessibilityLabel(title)
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        StatusBanner(kind: .info, text: "Saved")
        StatusBanner(kind: .warning, text: "You are offline")
        StatusBanner(kind: .failure, text: "That did not work")
        RetryPanel(title: "Could not load", message: "Check your connection.") {}
    }
    .padding(Theme.margin)
    .background(Theme.sage)
}
