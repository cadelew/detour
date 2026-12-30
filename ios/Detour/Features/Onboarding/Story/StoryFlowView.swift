import SwiftUI

struct StoryFlowView: View {
    @Binding var draft: OnboardingDraft
    var isReplay: Bool
    var onFinished: () -> Void
    var onCancelReplay: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var progress: Double = 0
    @State private var dragOrigin: Double?
    @AccessibilityFocusState private var focusedPage: StoryPage?

    private var page: StoryPage { StoryLogic.page(for: progress) }
    private var onDarkScene: Bool { page == .payoff || page == .cravings }

    var body: some View {
        ZStack {
            StoryScenery(
                progress: progress,
                isAnimating: scenePhase == .active && dragOrigin == nil,
                reduceMotion: reduceMotion
            )

            VStack(spacing: 0) {
                StoryTopBar(
                    page: page,
                    isReplay: isReplay,
                    onBack: goBack,
                    onSkip: skipToLaunch,
                    onCancel: onCancelReplay
                )

                pages
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomBar
            }
        }
        .sensoryFeedback(.selection, trigger: draft.weeklyHours)
        .sensoryFeedback(.selection, trigger: draft.minutes)
        .sensoryFeedback(.selection, trigger: draft.interests)
        .sensoryFeedback(.impact(weight: .light), trigger: page)
        .onChange(of: page) { _, newPage in
            focusedPage = newPage
        }
        .onAppear {
            focusedPage = page
            #if DEBUG
            applyDebugPage()
            #endif
        }
    }

    private var pages: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .top) {
                ForEach(StoryPage.allCases) { item in
                    if StoryLogic.isRendered(page: item, progress: progress) {
                        let distance = item.progress - progress
                        StoryPageContent(
                            page: item,
                            draft: $draft,
                            isReplay: isReplay,
                            appeared: abs(distance) < 0.08,
                            reduceMotion: reduceMotion,
                            focusedPage: $focusedPage
                        )
                        .frame(width: width, height: geo.size.height)
                        .offset(x: reduceMotion ? 0 : distance * width * 1.04)
                        .opacity(pageOpacity(distance: distance))
                        .allowsHitTesting(item == page && abs(distance) < 0.08)
                        .accessibilityHidden(item != page)
                    }
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(swipe(width: width))
        }
    }

    private var bottomBar: some View {
        VStack(spacing: Theme.rhythm) {
            Button(primaryTitle, action: primaryAction)
                .buttonStyle(StoryPrimaryButtonStyle(onDark: onDarkScene, enabled: canUsePrimary))
                .disabled(!canUsePrimary && page != .launch)
                .accessibilityIdentifier(primaryIdentifier)
                .sensoryFeedback(.success, trigger: page == .launch)

            if page == .launch, isReplay {
                EmptyView()
            }
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, Theme.rhythm)
        .padding(.bottom, Theme.margin)
        .background(onDarkScene ? Color.clear : Theme.canvas.opacity(0.001))
    }

    private var primaryTitle: String {
        switch page {
        case .welcome: return "Show me"
        case .problem: return "Too real"
        case .promise: return "I'm in"
        case .time, .payoff, .cravings: return "Continue"
        case .launch: return isReplay ? "Save changes" : "Take a detour"
        }
    }

    private var primaryIdentifier: String {
        switch page {
        case .launch: return isReplay ? "story-save" : "welcome-guided"
        default: return "story-next"
        }
    }

    private var canUsePrimary: Bool {
        StoryLogic.canAdvance(from: page, draft: draft)
    }

    private func primaryAction() {
        if page == .launch {
            onFinished()
            return
        }
        guard canUsePrimary else { return }
        animate(to: Double(page.rawValue + 1))
    }

    private func goBack() {
        guard page.rawValue > 0 else { return }
        animate(to: Double(page.rawValue - 1))
    }

    private func skipToLaunch() {
        animate(to: StoryPage.launch.progress)
    }

    #if DEBUG
    private func applyDebugPage() {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-DetourStoryPage"),
              args.indices.contains(index + 1),
              let pageIndex = Int(args[index + 1])
        else { return }
        progress = StoryLogic.clampedProgress(Double(pageIndex))
        if pageIndex >= 3 { draft.weeklyHours = draft.weeklyHours ?? 2 }
        if pageIndex >= 5, !draft.canContinueInterests {
            draft.interests = Array(Profile.interestChoices.prefix(3))
        }
    }
    #endif

    private func animate(to value: Double) {
        let animation: Animation = reduceMotion ? .easeInOut(duration: 0.25) : .smooth(duration: 0.7)
        withAnimation(animation) {
            progress = StoryLogic.clampedProgress(value)
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                let horizontal = abs(value.translation.width) > abs(value.translation.height)
                guard horizontal else { return }
                if dragOrigin == nil {
                    dragOrigin = progress
                }
                guard let origin = dragOrigin else { return }
                progress = StoryLogic.dragProgress(
                    from: origin,
                    translation: value.translation.width,
                    pageWidth: width,
                    draft: draft
                )
            }
            .onEnded { value in
                defer { dragOrigin = nil }
                guard let origin = dragOrigin else { return }
                let horizontal = abs(value.translation.width) > abs(value.translation.height)
                guard horizontal else {
                    animate(to: StoryLogic.page(for: origin).progress)
                    return
                }
                let target = StoryLogic.snapTarget(progress: progress, from: origin, draft: draft)
                animate(to: target)
            }
    }

    private func pageOpacity(distance: Double) -> Double {
        if reduceMotion {
            return max(0, 1 - abs(distance) * 2)
        }
        return max(0, 1 - abs(distance) * 0.85)
    }
}
