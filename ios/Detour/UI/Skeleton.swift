import SwiftUI

/// A card-shaped stand-in that breathes while something loads.
struct SkeletonCard: View {
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || reduceMotion)) { timeline in
            let beat = sin(timeline.date.timeIntervalSinceReferenceDate * .pi * 2 / 1.4)
            card.opacity(reduceMotion ? 1 : 0.8 + 0.2 * beat)
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private var card: some View {
        RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .fill(.white.opacity(0.7))
            .overlay(alignment: .leading) {
                if height >= 56 {
                    VStack(alignment: .leading, spacing: 10) {
                        Capsule().frame(width: 150, height: 12)
                        Capsule().frame(width: 90, height: 10)
                    }
                    .foregroundStyle(Theme.ink.opacity(0.1))
                    .padding(Theme.margin)
                }
            }
            .frame(height: height)
    }
}

/// Several placeholder cards, read as one "Loading".
struct SkeletonRows: View {
    var count: Int = 3
    var height: CGFloat = 84

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<max(count, 0), id: \.self) { _ in SkeletonCard(height: height) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

#Preview {
    VStack(spacing: 16) {
        SkeletonCard(height: 180)
        SkeletonRows()
    }
    .padding(Theme.margin)
    .background(Theme.sage)
}
