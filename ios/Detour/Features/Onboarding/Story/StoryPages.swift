import SwiftUI

struct StoryPageContent: View {
    var page: StoryPage
    @Binding var draft: OnboardingDraft
    var isReplay: Bool
    var appeared: Bool
    var reduceMotion: Bool
    @AccessibilityFocusState.Binding var focusedPage: StoryPage?

    var body: some View {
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

    @ViewBuilder
    private var pageBody: some View {
        switch page {
        case .welcome:
            welcome
        case .problem:
            copyBlock(
                headline: "Where did the week go?",
                body: "Work. Errands. Scrolling. A group chat full of plans that never happen."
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
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            DetourWordmark(size: .title)
            // Scenery draws the hero in the top half; keep that band clear for the photo.
            Color.clear
                .containerRelativeFrame(.vertical) { height, _ in height * 0.42 }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text("Hey. Fancy")
                    .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    .foregroundStyle(Theme.forest)
                LimeHighlight(text: "a detour?", font: .system(.largeTitle, design: .serif).weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedPage, equals: .welcome)
            Text("Life's better a little off course.")
                .font(Theme.body())
                .foregroundStyle(Theme.forest)
        }
        .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0)
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Take some of it back.", page: .promise)
            Text("Detour helps you turn a free hour into a story worth telling.")
                .font(Theme.body())
                .foregroundStyle(Theme.forest)
                .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.07)
            VStack(alignment: .leading, spacing: Theme.rhythm) {
                promiseRow("Quests that fit 15 minutes to 2 hours")
                promiseRow("Plans with your crew")
                promiseRow("Memories to keep")
            }
            .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.14)
        }
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("How much time could you win back each week?", page: .time)
            choiceGrid {
                ForEach(OnboardingDraft.weeklyHourChoices, id: \.self) { hours in
                    StoryChoiceButton(
                        title: hours == 1 ? "1 hour" : "\(hours) hours",
                        selected: draft.weeklyHours == hours,
                        identifier: "story-hours-\(hours)"
                    ) {
                        draft.weeklyHours = hours
                    }
                }
            }
            .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.07)
        }
    }

    private var payoff: some View {
        let hours = StoryLogic.payoffHours(weeklyHours: draft.weeklyHours)
        return VStack(alignment: .leading, spacing: Theme.rhythm) {
            header("That's", page: .payoff)
            StoryPayoffNumber(hours: hours, appeared: appeared, reduceMotion: reduceMotion)
            Text("hours a year.")
                .font(.system(.title, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.canvas)
            Text(StoryLogic.payoffDaysLine(weeklyHours: draft.weeklyHours))
                .font(Theme.body())
                .foregroundStyle(Theme.canvas)
                .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.07)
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
            .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.14)
        }
    }

    private var cravings: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("What are you craving?", page: .cravings)
            Text("Pick 3 to 5. They shape the detours you see first.")
                .font(Theme.body())
                .foregroundStyle(Theme.canvas)
                .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.07)
            choiceGrid {
                ForEach(Profile.interestChoices, id: \.self) { interest in
                    let selected = draft.interests.contains(interest)
                    StoryChoiceButton(
                        title: StoryLogic.cravingLabels[interest] ?? interest,
                        selected: selected,
                        enabled: selected || draft.uniqueInterests.count < 5,
                        identifier: "story-craving-\(interest)"
                    ) {
                        draft.toggleInterest(interest)
                    }
                }
            }
            .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.14)
            Button("Surprise me") {
                draft.applySurpriseInterests()
            }
            .font(Theme.body(.headline))
            .foregroundStyle(Theme.lime)
            .frame(minHeight: Theme.target)
            .accessibilityIdentifier("story-surprise")
        }
    }

    private var launch: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(isReplay ? "Your detours, retuned." : "Your first detour is waiting.", page: .launch)
            Text(StoryLogic.mirrorLine(interests: draft.uniqueInterests, minutes: draft.minutes))
                .font(Theme.body())
                .foregroundStyle(Theme.forest)
                .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.07)
            if !isReplay {
                Text("Next up: a quick sign-in.")
                    .font(Theme.body())
                    .foregroundStyle(Theme.forest)
                    .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.14)
            }
        }
    }

    private func copyBlock(headline: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(headline, page: page)
            Text(body)
                .font(Theme.body())
                .foregroundStyle(Theme.forest)
                .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0.07)
        }
    }

    private func header(_ text: String, page: StoryPage) -> some View {
        Text(text)
            .font(.system(.largeTitle, design: .serif).weight(.semibold))
            .foregroundStyle(page == .payoff || page == .cravings ? Theme.canvas : Theme.forest)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedPage, equals: page)
            .storyArrive(appeared: appeared, reduceMotion: reduceMotion, delay: 0)
    }

    private func promiseRow(_ text: String) -> some View {
        Text(text)
            .font(Theme.body(.headline))
            .foregroundStyle(Theme.forest)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: Theme.target, alignment: .leading)
            .background(Color.white.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func durationButton(_ minutes: Int, _ title: String) -> some View {
        StoryChoiceButton(
            title: title,
            selected: draft.minutes == minutes,
            identifier: "story-minutes-\(minutes)"
        ) {
            draft.minutes = minutes
        }
    }

    private func choiceGrid<Content: View>(@ViewBuilder content: @escaping () -> Content) -> some View {
        StoryChoiceGrid(content: content)
    }
}

private struct StoryPayoffNumber: View {
    var hours: Int
    var appeared: Bool
    var reduceMotion: Bool
    @State private var shown = 0

    var body: some View {
        Text("\(shown)")
            .font(.system(size: 88, weight: .semibold, design: .serif))
            .foregroundStyle(Theme.lime)
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .contentTransition(reduceMotion ? .identity : .numericText())
            .accessibilityLabel("\(hours) hours a year")
            .onChange(of: appeared) { _, isOn in
                guard isOn else { return }
                startCount()
            }
            .onChange(of: hours) { _, _ in
                shown = hours
            }
            .onAppear {
                if appeared { startCount() }
            }
    }

    private func startCount() {
        if reduceMotion {
            shown = hours
            return
        }
        shown = 0
        withAnimation(.easeOut(duration: 0.9)) {
            shown = hours
        }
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

    var body: some View {
        ZStack {
            StoryScenery(progress: 6, isAnimating: false, reduceMotion: true)
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                Spacer()
                Text("Welcome back.")
                    .font(.system(.largeTitle, design: .serif).weight(.semibold))
                    .foregroundStyle(Theme.forest)
                    .accessibilityAddTraits(.isHeader)
                Text("Ready for another detour?")
                    .font(Theme.body())
                    .foregroundStyle(Theme.forest)
                Spacer()
                Button("Take a detour", action: onTakeDetour)
                    .buttonStyle(StoryPrimaryButtonStyle(onDark: false))
                    .accessibilityIdentifier("welcome-guided")
                Button("See the intro again", action: onSeeIntro)
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.forest)
                    .frame(maxWidth: .infinity, minHeight: Theme.target)
                    .accessibilityIdentifier("story-replay-intro")
            }
            .padding(Theme.margin)
        }
    }
}

private extension View {
    func storyArrive(appeared: Bool, reduceMotion: Bool, delay: Double) -> some View {
        opacity(appeared || reduceMotion ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 16)
            .animation(reduceMotion ? .easeInOut(duration: 0.25) : .smooth(duration: 0.45).delay(delay), value: appeared)
    }
}
