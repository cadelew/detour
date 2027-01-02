import SwiftUI

/// A fade and a small rise the first time something appears. Only the fade when motion is reduced.
private struct Entrance: ViewModifier {
    var index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                // `shown` is set at once, so a cut-off animation still ends fully visible.
                guard !shown else { return }
                withAnimation(.easeOut(duration: 0.3).delay(min(Double(max(index, 0)) * 0.06, 0.3))) { shown = true }
            }
    }
}

/// A small sideways shake each time `trigger` changes, for "that did not work".
struct ErrorShake: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: trigger) { [reduceMotion] view, x in
            view.offset(x: reduceMotion ? 0 : x)
        } keyframes: { _ in
            LinearKeyframe(-8, duration: 0.06)
            LinearKeyframe(7, duration: 0.08)
            LinearKeyframe(-5, duration: 0.08)
            LinearKeyframe(3, duration: 0.07)
            LinearKeyframe(0, duration: 0.06)
        }
    }
}

extension View {
    /// `index` staggers neighbors. The whole stagger stays within 0.3 seconds.
    func entrance(_ index: Int = 0) -> some View { modifier(Entrance(index: index)) }

    func shake(trigger: Int) -> some View { modifier(ErrorShake(trigger: trigger)) }
}

#Preview {
    struct Demo: View {
        @State private var misses = 0
        var body: some View {
            VStack(spacing: 12) {
                ForEach(0..<4) { index in
                    Text("Row \(index + 1)").paperCard().entrance(index)
                }
                Button("Shake") { misses += 1 }
                    .buttonStyle(PrimaryButtonStyle())
                    .shake(trigger: misses)
            }
            .padding(Theme.margin)
            .frame(maxHeight: .infinity)
            .background(Theme.sage)
        }
    }
    return Demo()
}
