import SwiftUI

struct StoryPageContent: View {
    var page: StoryPage
    @Binding var draft: OnboardingDraft
    var isReplay: Bool
    var distance: Double
    var pageWidth: CGFloat
    var reduceMotion: Bool
    var playWelcomeEntrance: Bool
    var welcomeEntered: Bool
    @Binding var countedPayoffHours: Int?
    @AccessibilityFocusState.Binding var focusedPage: StoryPage?

    private var onDark: Bool { page == .payoff || page == .cravings }
    private var ink: Color { onDark ? Theme.canvas : Theme.forest }

    var body: some View {
        Group {
            if page == .welcome {
                welcome
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                        pageBody
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, Theme.rhythm)
                    .padding(.bottom, Theme.margin)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    @ViewBuilder
    private var pageBody: some View {
        switch page {
        case .welcome:
            EmptyView()
        case .problem:
            copyBlock(
                headline: "Where did the week go?",
                body: "Work. Errands. Scrolling. A group chat full of plans that never happen.",
                bodySize: .title3
            )
        case .promise:
            promise
        case .time:
            time
        case .payoff:
            payoff
        case .cravings:
            cravings
        case .launch:
            launch
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .containerRelativeFrame(.vertical) { height, _ in height * 0.46 }
                .accessibilityHidden(true)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                    VStack(alignment: .leading, spacing: 8) {
                        StoryHeadlineText(text: "Hey. Fancy", large: true, color: Theme.forest)
                        LimeHighlight(text: "a detour?", font: StoryType.headline(large: true))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusedPage, equals: .welcome)
                    .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
                    .storyWelcomeEntrance(play: playWelcomeEntrance, entered: welcomeEntered, reduceMotion: reduceMotion, delay: 0)

                    Text("Life's better a little off course.")
                        .font(.title3)
                        .foregroundStyle(Theme.forest)
                        .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
                        .storyWelcomeEntrance(play: playWelcomeEntrance, entered: welcomeEntered, reduceMotion: reduceMotion, delay: 0.07)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, Theme.rhythm)
                .padding(.bottom, Theme.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Take some of it back.", large: false)
            Text("Detour helps you turn a free hour into a story worth telling.")
                .font(.title3)
                .foregroundStyle(Theme.forest)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            VStack(alignment: .leading, spacing: Theme.rhythm) {
                promiseRow("Quests that fit 15 minutes to 2 hours", symbol: "clock")
                promiseRow("Plans with your crew", symbol: "person.2.fill")
                promiseRow("Memories to keep", symbol: "photo.on.rectangle")
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("How much time could you win back each week?", large: false)
            choiceGrid {
                ForEach(OnboardingDraft.weeklyHourChoices, id: \.self) { hours in
                    StoryChoiceButton(
                        title: hours == 1 ? "1 hour" : "\(hours) hours",
                        selected: draft.weeklyHours == hours,
                        onDark: false,
                        identifier: "story-hours-\(hours)"
                    ) {
                        draft.weeklyHours = hours
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var payoff: some View {
        let hours = StoryLogic.payoffHours(weeklyHours: draft.weeklyHours)
        return VStack(alignment: .leading, spacing: Theme.rhythm) {
            VStack(alignment: .leading, spacing: 4) {
                StoryHeadlineText(text: "That's", large: false, color: Theme.canvas)
                StoryPayoffNumber(
                    hours: hours,
                    reduceMotion: reduceMotion,
                    countedHours: $countedPayoffHours
                )
                Text("hours a year.")
                    .font(.system(.title, design: .serif).weight(.semibold))
                    .foregroundStyle(Theme.canvas)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("That's \(hours) hours a year.")
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedPage, equals: .payoff)
            .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)

            Text(StoryLogic.payoffDaysLine(weeklyHours: draft.weeklyHours))
                .font(Theme.body())
                .foregroundStyle(Theme.canvas)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            Text("How long should a detour be?")
                .font(Theme.body(.headline))
                .foregroundStyle(Theme.canvas)
                .padding(.top, Theme.rhythm)
            choiceGrid {
                durationButton(15, "15 min")
                durationButton(30, "30 min")
                durationButton(60, "1 hour")
                durationButton(120, "2 hours")
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var cravings: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("What are you craving?", large: false)
            Text("Pick 3 to 5. They shape the detours you see first.")
                .font(Theme.body())
                .foregroundStyle(Theme.canvas)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            StoryCravingGrid(draft: $draft)
                .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
            Button {
                draft.applySurpriseInterests()
            } label: {
                Label("Surprise me", systemImage: "dice")
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.lime)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .overlay(
                        Capsule().stroke(Theme.lime, lineWidth: 1.5)
                    )
            }
            .accessibilityIdentifier("story-surprise")
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var launch: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(isReplay ? "Your detours, retuned." : "Your first detour is waiting.", large: true)
            Text(StoryLogic.mirrorLine(interests: draft.uniqueInterests, minutes: draft.minutes))
                .font(.title3)
                .foregroundStyle(Theme.forest)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            if !isReplay {
                Text("Next up: a quick sign-in.")
                    .font(.title3)
                    .foregroundStyle(Theme.forest)
                    .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            }
        }
    }

    private func copyBlock(headline: String, body: String, bodySize: Font) -> some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(headline, large: true)
            Text(body)
                .font(bodySize)
                .foregroundStyle(Theme.forest)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
        }
    }

    private func header(_ text: String, large: Bool) -> some View {
        StoryHeadlineText(text: text, large: large, color: ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedPage, equals: page)
            .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
    }

    private func promiseRow(_ text: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(width: 32, height: 32)
                .background(Theme.lime)
                .clipShape(Circle())
                .accessibilityHidden(true)
            Text(text)
                .font(Theme.body(.headline))
                .foregroundStyle(Theme.forest)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(Theme.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func durationButton(_ minutes: Int, _ title: String) -> some View {
        StoryChoiceButton(
            title: title,
            selected: draft.minutes == minutes,
            onDark: true,
            identifier: "story-minutes-\(minutes)"
        ) {
            draft.minutes = minutes
        }
    }

    private func choiceGrid<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        StoryChoiceGrid(content: content)
    }
}

struct StoryHeadlineText: View {
    var text: String
    var large: Bool
    var color: Color
    @ScaledMetric(relativeTo: .largeTitle) private var largeSize = 42.0
    @ScaledMetric(relativeTo: .title) private var regularSize = 36.0

    var body: some View {
        Text(text)
            .font(.system(size: large ? largeSize : regularSize, weight: .semibold, design: .serif))
            .foregroundStyle(color)
    }
}

enum StoryType {
    static func headline(large: Bool) -> Font {
        .system(large ? .largeTitle : .title, design: .serif).weight(.semibold)
    }
}

private struct StoryPayoffNumber: View {
    var hours: Int
    var reduceMotion: Bool
    @Binding var countedHours: Int?
    @State private var shown: Double = 0

    var body: some View {
        StoryCountingText(value: shown)
            .font(.system(size: 88, weight: .semibold, design: .serif))
            .foregroundStyle(Theme.lime)
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .onAppear { startIfNeeded() }
            .onChange(of: hours) { _, _ in startIfNeeded() }
    }

    private func startIfNeeded() {
        if countedHours == hours {
            shown = Double(hours)
            return
        }
        countedHours = hours
        if reduceMotion {
            shown = Double(hours)
            return
        }
        shown = 0
        withAnimation(.easeOut(duration: 0.9)) {
            shown = Double(hours)
        }
    }
}

private struct StoryCountingText: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))")
    }
}

private struct StoryCravingGrid: View {
    @Binding var draft: OnboardingDraft
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
        LazyVGrid(columns: columns, spacing: Theme.rhythm) {
            ForEach(Profile.interestChoices, id: \.self) { interest in
                StoryCravingTile(
                    interest: interest,
                    selected: draft.interests.contains(interest),
                    enabled: draft.interests.contains(interest) || draft.uniqueInterests.count < 5
                ) {
                    draft.toggleInterest(interest)
                }
            }
        }
    }
}

private struct StoryCravingTile: View {
    var interest: String
    var selected: Bool
    var enabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .overlay {
                    Image(Theme.photoName(for: interest))
                        .resizable()
                        .scaledToFill()
                }
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [Theme.forest.opacity(0), Theme.forest.opacity(0.82)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 44)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(StoryLogic.cravingLabels[interest] ?? interest)
                        .font(Theme.body(.subheadline).weight(.semibold))
                        .foregroundStyle(Theme.canvas)
                        .padding(10)
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.forest)
                            .frame(width: 22, height: 22)
                            .background(Theme.lime)
                            .clipShape(Circle())
                            .padding(8)
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(selected ? Theme.lime : Color.clear, lineWidth: 3)
                )
        }
        .buttonStyle(StoryPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier("story-craving-\(interest)")
        .accessibilityLabel(StoryLogic.cravingLabels[interest] ?? interest)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

private struct StoryChoiceGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]
        LazyVGrid(columns: columns, spacing: Theme.rhythm, content: content)
    }
}

struct StoryReturningView: View {
    var onTakeDetour: () -> Void
    var onSeeIntro: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            StoryScenery(
                progress: 6,
                isAnimating: scenePhase == .active,
                reduceMotion: reduceMotion
            )
            StoryPalette.sceneColor(progress: 6)
                .opacity(0.86)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) {
                StoryWordmark(light: false, hidePeriod: false, onPeriodCenter: { _ in })
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, Theme.rhythm)
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                        StoryHeadlineText(text: "Welcome back.", large: true, color: Theme.forest)
                            .accessibilityAddTraits(.isHeader)
                        Text("Ready for another detour?")
                            .font(.title3)
                            .foregroundStyle(Theme.forest)
                    }
                    .padding(Theme.margin)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button("Take a detour", action: onTakeDetour)
                    .buttonStyle(StoryPrimaryButtonStyle(onDark: false))
                    .accessibilityIdentifier("welcome-guided")
                    .padding(.horizontal, Theme.margin)
                Button("See the intro again", action: onSeeIntro)
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.forest)
                    .frame(maxWidth: .infinity, minHeight: Theme.target)
                    .accessibilityIdentifier("story-replay-intro")
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, Theme.margin)
            }
        }
    }
}

private extension View {
    func storyShift(distance: Double, width: CGFloat, factor: Double, reduceMotion: Bool) -> some View {
        offset(x: reduceMotion ? 0 : distance * width * factor)
    }

    func storyWelcomeEntrance(play: Bool, entered: Bool, reduceMotion: Bool, delay: Double) -> some View {
        let hidden = play && !entered && !reduceMotion
        return opacity(hidden ? 0 : 1)
            .offset(y: hidden ? 16 : 0)
            .animation(reduceMotion ? nil : .smooth(duration: 0.45).delay(delay), value: entered)
    }
}
