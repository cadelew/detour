import SwiftUI

struct StatusBanner: View {
    enum Kind {
        case info, warning, failure
    }

    var kind: Kind
    var text: String

    var body: some View {
        Text(text)
            .font(Theme.body(.callout))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.margin)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .accessibilityAddTraits(.isStaticText)
            .onAppear {
                switch kind {
                case .info: break
                case .warning: Haptics.warning()
                case .failure: Haptics.failure()
                }
            }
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
