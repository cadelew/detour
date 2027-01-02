import SwiftUI

/// One pop of paper scraps each time `trigger` goes up. Still when motion is reduced.
struct ConfettiBurst: View {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?
    /// The last trigger seen, so coming back on screen does not pop again.
    @State private var fired = 0

    private static let life = 1.5
    private static let colors = [Theme.lime, Theme.berry, Theme.sun, .white, Theme.plum, Theme.pink]

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { timeline in
            Canvas { context, size in
                guard let start else { return }
                let t = timeline.date.timeIntervalSince(start)
                guard t < Self.life else { return }
                for index in 0..<34 {
                    // Golden-angle spacing scatters the scraps without storing random numbers.
                    let angle = Double(index) * 2.4, speed = 170 + Double(index * 37 % 130)
                    let reach = speed * (1 - exp(-2.6 * t))
                    var scrap = context
                    scrap.translateBy(x: size.width / 2 + cos(angle) * reach, y: size.height / 2 + sin(angle) * reach - 60 * t + 190 * t * t)
                    scrap.rotate(by: .radians(angle + t * 5))
                    scrap.opacity = min(1, (Self.life - t) * 2.5)
                    scrap.fill(Path(roundedRect: CGRect(x: -5, y: -3, width: 10, height: 7), cornerRadius: 2),
                               with: .color(Self.colors[index % Self.colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            if trigger > fired && !reduceMotion { start = .now }
            fired = trigger
            // Also finishes a burst that was cut off by leaving the screen, so the timeline always stops.
            guard let began = start else { return }
            let left = Self.life - Date.now.timeIntervalSince(began)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            if !Task.isCancelled { start = nil }
        }
    }
}

#Preview {
    struct Demo: View {
        @State private var pops = 0
        var body: some View {
            Button("Pop") { pops += 1 }
                .buttonStyle(PrimaryButtonStyle())
                .padding(Theme.margin)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { ConfettiBurst(trigger: pops) }
                .background(Theme.sage)
        }
    }
    return Demo()
}
