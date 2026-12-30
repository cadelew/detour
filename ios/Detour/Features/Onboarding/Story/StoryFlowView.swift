import SwiftUI

final class StoryProgressBox {
    var value: Double = 0
}

struct StoryProgressProbe: ViewModifier, Animatable {
    var progress: Double
    var box: StoryProgressBox

    var animatableData: Double {
        get { progress }
        set {
            progress = newValue
            box.value = newValue
        }
    }

    func body(content: Content) -> some View {
        content
    }
}

private enum StoryDragAxis {
    case horizontal
    case vertical
}

struct StoryFlowView: View {
    @Binding var draft: OnboardingDraft
    @Binding var progress: Double
    var isReplay: Bool
    var isSaving: Bool
    var onFinished: () -> Void
    var onCancelReplay: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var progressBox = StoryProgressBox()
    @State private var dragOrigin: Double?
    @State private var dragAxis: StoryDragAxis?
    @State private var lastPredicted: Double = 0
    @State private var sceneryEpoch = 0
    @State private var successPulse = 0
    @State private var welcomeEntered = false
    @State private var playWelcomeEntrance = true
    @State private var countedPayoffHours: Int?
    @State private var wordmarkDot: CGPoint?
    @GestureState private var dragActive = false
    @AccessibilityFocusState private var focusedPage: StoryPage?

    private var page: StoryPage { StoryLogic.page(for: progress) }
    private var onDarkScene: Bool { page == .payoff || page == .cravings }
    private var onWelcomePhoto: Bool { progress < 0.45 }

    var body: some View {
        ZStack {
            StoryScenery(
                progress: progress,
                isAnimating: scenePhase == .active,
                reduceMotion: reduceMotion
            )
            .id(sceneryEpoch)
            .transition(.opacity)

            StoryPalette.sceneColor(progress: progress)
                .opacity(0.86 * min(1, progress))
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                StoryTopBar(
                    page: page,
                    progress: progress,
                    isReplay: isReplay,
                    onPhoto: onWelcomePhoto,
                    onBack: goBack,
                    onSkip: skipToLaunch,
                    onCancel: onCancelReplay
                )

                if progress < 1 {
                    StoryWordmark(
                        light: onWelcomePhoto,
                        hidePeriod: true,
                        onPeriodCenter: { wordmarkDot = $0 }
                    )
                    .padding(.horizontal, Theme.margin)
                    .opacity(max(0, 1 - progress))
                    .accessibilityHidden(progress > 0.5)
                }

                pages
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomBar
            }
        }
        .coordinateSpace(name: "story-canvas")
        .modifier(StoryProgressProbe(progress: progress, box: progressBox))
        .sensoryFeedback(.selection, trigger: draft.weeklyHours)
        .sensoryFeedback(.selection, trigger: draft.minutes)
        .sensoryFeedback(.selection, trigger: draft.interests)
        .sensoryFeedback(.impact(weight: .light), trigger: page)
        .sensoryFeedback(.success, trigger: successPulse)
        .onChange(of: page) { _, newPage in
            focusedPage = newPage
        }
        .onChange(of: dragActive) { _, active in
            if !active {
                finishDragIfNeeded()
            }
        }
        .onAppear {
            progressBox.value = progress
            focusedPage = page
            if progress > 0.01 {
                playWelcomeEntrance = false
                welcomeEntered = true
            } else {
                welcomeEntered = true
            }
            _ = wordmarkDot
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
                            distance: distance,
                            pageWidth: width,
                            reduceMotion: reduceMotion,
                            playWelcomeEntrance: playWelcomeEntrance && item == .welcome,
                            welcomeEntered: welcomeEntered,
                            countedPayoffHours: $countedPayoffHours,
                            focusedPage: $focusedPage
                        )
                        .frame(width: width, height: geo.size.height)
                        .opacity(max(0, 1 - abs(distance) * 1.7))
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
        Button(primaryTitle, action: primaryAction)
            .buttonStyle(StoryPrimaryButtonStyle(onDark: onDarkScene, enabled: canUsePrimary && !isSaving))
            .disabled((!canUsePrimary && page != .launch) || isSaving)
            .accessibilityIdentifier(primaryIdentifier)
            .accessibilityHint(continueHint)
            .padding(.horizontal, Theme.margin)
            .padding(.top, Theme.rhythm)
            .padding(.bottom, Theme.margin)
    }

    private var continueHint: String {
        if page == .time, !canUsePrimary { return "Choose an answer to continue" }
        if page == .cravings, !canUsePrimary { return "Pick at least 3 to continue" }
        return ""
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
            guard !isSaving else { return }
            successPulse += 1
            onFinished()
            return
        }
        guard canUsePrimary else { return }
        go(to: Double(page.rawValue + 1))
    }

    private func goBack() {
        guard page.rawValue > 0 else { return }
        go(to: Double(page.rawValue - 1))
    }

    private func skipToLaunch() {
        go(to: StoryPage.launch.progress)
    }

    private func go(to value: Double) {
        let target = StoryLogic.clampedProgress(value)
        let jump = abs(target - progressBox.value) > 1
        if jump || reduceMotion {
            withAnimation(.easeInOut(duration: 0.5)) {
                sceneryEpoch += 1
            }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                progress = target
            }
            progressBox.value = target
            return
        }
        withAnimation(.smooth(duration: 0.7)) {
            progress = target
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($dragActive) { _, state, _ in
                state = true
            }
            .onChanged { value in
                if dragAxis == nil {
                    dragAxis = abs(value.translation.width) > abs(value.translation.height) ? .horizontal : .vertical
                }
                guard dragAxis == .horizontal else { return }
                if dragOrigin == nil {
                    let start = progressBox.value
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        progress = start
                    }
                    dragOrigin = start
                }
                guard let origin = dragOrigin else { return }
                progress = StoryLogic.dragProgress(
                    from: origin,
                    translation: value.translation.width,
                    pageWidth: width,
                    draft: draft
                )
                lastPredicted = StoryLogic.dragProgress(
                    from: origin,
                    translation: value.predictedEndTranslation.width,
                    pageWidth: width,
                    draft: draft
                )
                progressBox.value = progress
            }
            .onEnded { _ in
                finishDragIfNeeded()
            }
    }

    private func finishDragIfNeeded() {
        defer {
            dragOrigin = nil
            dragAxis = nil
        }
        guard let origin = dragOrigin else { return }
        guard dragAxis == .horizontal else { return }
        let target = StoryLogic.snapTarget(
            progress: progress,
            predicted: lastPredicted,
            from: origin,
            draft: draft
        )
        go(to: target)
    }
}
