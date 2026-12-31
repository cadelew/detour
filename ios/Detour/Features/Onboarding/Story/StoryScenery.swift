import SwiftUI

/// Full-bleed, decorative, ignores hit testing, hidden from accessibility.
struct StoryScenery: View {
    var progress: Double
    var isAnimating: Bool
    var reduceMotion: Bool

    var body: some View {
        ZStack {
            StoryPalette.sceneColor(progress: progress)
            Color.clear
                .overlay {
                    Image("DetourWelcome")
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .opacity(welcomePhotoOpacity)
            LinearGradient(
                colors: [
                    Color.black.opacity(0.18),
                    Color.black.opacity(0.08),
                    Color.black.opacity(0.55)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(welcomePhotoOpacity)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var welcomePhotoOpacity: Double {
        1 - min(max(progress, 0), 1)
    }
}
