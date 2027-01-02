import SwiftUI

/// A number that rolls to its new value. The caller sets font and color.
struct CountingText: View {
    var value: Int
    var prefix: String
    var suffix: String
    @State private var shown: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(value: Int, prefix: String = "", suffix: String = "") {
        self.value = value
        self.prefix = prefix
        self.suffix = suffix
        _shown = State(initialValue: value)
    }

    var body: some View {
        Text(verbatim: prefix + shown.formatted() + suffix)
            .monospacedDigit()
            .contentTransition(reduceMotion ? .identity : .numericText(value: Double(shown)))
            .onChange(of: value, initial: true) {
                guard shown != value else { return }
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.5)) { shown = value }
            }
            // VoiceOver gets where it is going, not the numbers on the way.
            .accessibilityLabel(Text(verbatim: prefix + value.formatted() + suffix))
    }
}

#Preview {
    struct Demo: View {
        @State private var coins = 40
        var body: some View {
            VStack(spacing: 16) {
                CountingText(value: coins, suffix: " coins")
                    .font(Theme.title(.largeTitle))
                    .foregroundStyle(Theme.ink)
                Button("Add 25") { coins += 25 }.buttonStyle(PrimaryButtonStyle())
            }
            .padding(Theme.margin)
            .frame(maxHeight: .infinity)
            .background(Theme.sage)
        }
    }
    return Demo()
}
