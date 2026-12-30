import SwiftUI

/// Full-bleed, decorative, ignores hit testing, hidden from accessibility.
struct StoryScenery: View {
    var progress: Double
    var isAnimating: Bool
    var reduceMotion: Bool

    var body: some View {
        StoryPalette.sceneColor(progress: progress)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
