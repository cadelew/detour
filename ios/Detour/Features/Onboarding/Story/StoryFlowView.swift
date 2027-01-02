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
    @State private var destination: Double?
    @State private var navigationID = 0
    @State private var wordmarkDot: CGPoint?
    @GestureState private var dragActive = false
    @AccessibilityFocusState private var focusedPage: StoryPage?
    @FocusState private var nameFocused: StoryPage?

    private var page: StoryPage { StoryLogic.page(for: progress) }
    private var controlPage: StoryPage {
        if dragOrigin != nil { return StoryLogic.page(for: dragOrigin ?? progress) }
        if let destination { return StoryLogic.page(for: destination) }
        return page
    }
    private var onDarkScene: Bool { page.usesDarkChrome }

    var body: some View {
        ZStack {
            StoryScenery(
                progress: progress,
                isAnimating: scenePhase == .active,
                reduceMotion: reduceMotion,
                visitor: draft.companion.look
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
                    page: controlPage,
                    progress: progress,
                    isReplay: isReplay,
                    onBack: goBack,
                    onSkip: onFinished,
                    onCancel: onCancelReplay
                )

                StoryWordmark(
                    light: false,
                    hidePeriod: false,
                    onPeriodCenter: { wordmarkDot = $0 }
                )
                .padding(.horizontal, Theme.margin)
                .opacity(max(0, 1 - progress))
                .frame(height: progress < 1 ? nil : 0, alignment: .top)
                .clipped()
                .accessibilityHidden(progress > 0.5)
                .allowsHitTesting(false)

                pages
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                bottomBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .coordinateSpace(name: "story-canvas")
        .preference(key: DarkWall.self, value: onDarkScene)
        .modifier(StoryProgressProbe(progress: progress, box: progressBox))
        .sensoryFeedback(.selection, trigger: draft.scrollBand)
        .sensoryFeedback(.selection, trigger: draft.ageBand)
        .sensoryFeedback(.selection, trigger: draft.minutes)
        .sensoryFeedback(.selection, trigger: draft.interests)
        .sensoryFeedback(.selection, trigger: draft.blockers)
        .sensoryFeedback(.selection, trigger: draft.sideQuest)
        .sensoryFeedback(.selection, trigger: draft.minutesUnsure)
        .sensoryFeedback(.selection, trigger: draft.find)
        .sensoryFeedback(.selection, trigger: draft.pace)
        .sensoryFeedback(.success, trigger: successPulse)
        .onChange(of: controlPage) { _, newPage in
            focusedPage = newPage
            if newPage != nameFocused { nameFocused = nil }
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
                    if StoryLogic.isRendered(page: item, progress: progress, destination: destination) {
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
                            focusedPage: $focusedPage,
                            nameFocused: $nameFocused,
                            onNameSubmit: submitName
                        )
                        .frame(width: width, height: geo.size.height)
                        .clipped()
                        .opacity(max(0, 1 - abs(distance) * 1.7))
                        .allowsHitTesting(item == controlPage && abs(distance) < 0.35)
                        .accessibilityHidden(item != controlPage)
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
            .disabled(!canUsePrimary || isSaving)
            .accessibilityIdentifier(primaryIdentifier)
            .accessibilityHint(continueHint)
            .padding(.horizontal, Theme.margin)
            .padding(.top, Theme.rhythm)
            .padding(.bottom, Theme.margin)
    }

    private var continueHint: String {
        guard !canUsePrimary else { return "" }
        switch controlPage {
        case .landing: return "Knock on the hatch until it opens"
        case .alienName: return "Give your alien a name to continue"
        case .tinyDetour: return "Take the tiny detour to continue"
        case .pledge: return "Hold the button above to continue"
        case .scroll, .age, .sideQuest, .blocker, .pace: return "Choose an answer to continue"
        case .cravings: return "Pick at least 3 to continue"
        default: return ""
        }
    }

    private var primaryTitle: String {
        switch controlPage {
        case .welcome: return "Show me"
        case .landing: return draft.arrived ? "Say hi" : "Knock to open"
        case .alienName: return "That's the one"
        case .promise: return "I do"
        case .reality: return "Let's do that"
        case .blocker: return draft.blockers.isEmpty ? "Pick up to 2" : "Continue"
        case .cravings:
            let missing = 3 - draft.uniqueInterests.count
            return missing > 0 ? "Pick \(missing) more" : "Continue"
        case .pledge: return isReplay ? "Save changes" : "Continue"
        default: return "Continue"
        }
    }

    private var primaryIdentifier: String {
        controlPage == .pledge && isReplay ? "story-save" : "story-next"
    }

    private var canUsePrimary: Bool {
        StoryLogic.canAdvance(from: controlPage, draft: draft)
    }

    private var isNavigating: Bool {
        destination != nil && dragOrigin == nil
    }

    private func primaryAction() {
        guard !isNavigating else { return }
        nameFocused = nil
        if controlPage == .pledge {
            guard !isSaving, canUsePrimary else { return }
            successPulse += 1
            onFinished()
            return
        }
        guard canUsePrimary else { return }
        go(to: Double(controlPage.rawValue + 1))
    }

    private func submitName() {
        guard controlPage == .name || controlPage == .alienName else { return }
        primaryAction()
    }

    private func goBack() {
        guard !isNavigating else { return }
        guard controlPage.rawValue > 0 else { return }
        nameFocused = nil
        go(to: Double(controlPage.rawValue - 1))
    }

    private func go(to value: Double) {
        let target = StoryLogic.clampedProgress(value)
        let origin = destination ?? progressBox.value
        let jump = abs(target - origin) > 1.01
        navigationID += 1
        let id = navigationID
        destination = target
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
            destination = nil
            return
        }
        withAnimation(.smooth(duration: 0.55)) {
            progress = target
        } completion: {
            guard id == navigationID else { return }
            progress = target
            progressBox.value = target
            destination = nil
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
                    nameFocused = nil
                    navigationID += 1
                    destination = nil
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
        if target != StoryLogic.page(for: origin).progress { Haptics.press() }
        go(to: target)
    }
}
