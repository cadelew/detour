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
    @AccessibilityFocusState.Binding var focusedPage: StoryPage?
    var nameFocused: FocusState<Bool>.Binding
    var onNameSubmit: () -> Void

    private var onDark: Bool { page.usesDarkChrome }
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
                .scrollDismissesKeyboard(.interactively)
                .clipped()
            }
        }
    }

    @ViewBuilder
    private var pageBody: some View {
        switch page {
        case .welcome:
            EmptyView()
        case .name:
            name
        case .scroll:
            scroll
        case .age:
            age
        case .payoff:
            payoff
        case .promise:
            promise
        case .blocker:
            blocker
        case .reflection:
            reflection
        case .cravings:
            cravings
        case .length:
            length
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
                        StoryHeadlineText(text: "Hey.", large: true, color: Theme.canvas)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            StoryHeadlineText(text: "Fancy", large: true, color: Theme.canvas)
                            LimeHighlight(text: "a detour?", font: StoryType.headline(large: true))
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusedPage, equals: .welcome)
                    .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
                    .storyWelcomeEntrance(play: playWelcomeEntrance, entered: welcomeEntered, reduceMotion: reduceMotion, delay: 0)

                    Text("Life's better a little off course.")
                        .font(.title3)
                        .foregroundStyle(Theme.canvas)
                        .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
                        .storyWelcomeEntrance(play: playWelcomeEntrance, entered: welcomeEntered, reduceMotion: reduceMotion, delay: 0.07)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, Theme.rhythm)
                .padding(.bottom, Theme.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipped()
        }
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("What should we call you?", large: false)
            TextField("First name", text: $draft.firstName)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused(nameFocused)
                .font(Theme.body(.title3))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, Theme.margin)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(Theme.canvas)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityIdentifier("story-first-name")
                .accessibilityLabel("First name")
                .accessibilityHint("Optional")
                .onChange(of: draft.firstName) { _, newValue in
                    let clipped = StoryLogic.clippedFirstNameInput(newValue)
                    if clipped != newValue {
                        draft.firstName = clipped
                    }
                }
                .onSubmit(onNameSubmit)
                .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var scroll: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("How long do you scroll each day?", large: false)
            VStack(spacing: Theme.rhythm) {
                ForEach(ScrollBand.allCases) { band in
                    StoryChoiceButton(
                        title: band.title,
                        selected: draft.scrollBand == band,
                        onDark: false,
                        identifier: "story-scroll-\(band.rawValue)"
                    ) {
                        draft.scrollBand = band
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var age: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("How old are you?", large: false)
            VStack(spacing: Theme.rhythm) {
                ForEach(AgeBand.allCases) { band in
                    StoryChoiceButton(
                        title: band.title,
                        selected: draft.ageBand == band,
                        onDark: false,
                        identifier: "story-age-\(band.rawValue)"
                    ) {
                        draft.ageBand = band
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var payoff: some View {
        let hours = StoryLogic.hoursPerYear(scroll: draft.scrollBand)
        let days = StoryLogic.daysPerYear(scroll: draft.scrollBand)
        let life = StoryLogic.lifeAmount(scroll: draft.scrollBand, age: draft.ageBand)
        return VStack(alignment: .leading, spacing: Theme.rhythm * 3) {
            payoffStat(
                value: Double(hours),
                unit: "hours a year",
                format: { StoryLogic.formattedHours(Int($0.rounded())) },
                delay: 0
            )
            payoffStat(
                value: Double(days),
                unit: "days a year",
                format: { "\(Int($0.rounded()))" },
                delay: 0.12
            )
            payoffStat(
                value: life.value,
                unit: life.unit,
                format: StoryLogic.formattedYears,
                delay: 0.24
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("That's \(StoryLogic.formattedHours(hours)) hours a year, \(days) days a year, and \(StoryLogic.formattedYears(life.value)) \(life.unit).")
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($focusedPage, equals: .payoff)
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Don't you wish you could take some of that time back?", large: true)
            Text("And make real memories.")
                .font(.title3)
                .foregroundStyle(Theme.forest)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
        }
    }

    private var blocker: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("What usually gets in the way?", large: false)
            VStack(spacing: Theme.rhythm) {
                ForEach(DetourBlocker.allCases) { option in
                    StoryChoiceButton(
                        title: option.title,
                        selected: draft.blocker == option,
                        onDark: false,
                        identifier: "story-blocker-\(option.rawValue)"
                    ) {
                        draft.blocker = option
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var reflection: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(StoryLogic.reflectionLine(blocker: draft.blocker, firstName: draft.firstName), large: true)
        }
    }

    private func payoffStat(
        value: Double,
        unit: String,
        format: @escaping (Double) -> String,
        delay: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            StoryPayoffNumber(
                value: value,
                format: format,
                reduceMotion: reduceMotion,
                play: abs(distance) < 0.45,
                delay: delay
            )
            Text(unit)
                .font(.system(.title, design: .serif).weight(.semibold))
                .foregroundStyle(Theme.canvas)
        }
        .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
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

    private var length: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("How long should a detour be?", large: false)
            choiceGrid {
                durationButton(15, "15 min")
                durationButton(30, "30 min")
                durationButton(60, "1 hour")
                durationButton(120, "2 hours")
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var launch: some View {
        let sample = StoryLogic.sampleDetour(for: draft)
        return VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(StoryLogic.sampleHeadline(firstName: draft.firstName, isReplay: isReplay), large: true)
            StorySampleCard(sample: sample)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            if !isReplay {
                Text("Next up: a quick sign-in.")
                    .font(.title3)
                    .foregroundStyle(Theme.forest)
                    .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            }
        }
    }

    private func header(_ text: String, large: Bool) -> some View {
        StoryHeadlineText(text: text, large: large, color: ink)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focusedPage, equals: page)
            .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
    }

    private func durationButton(_ minutes: Int, _ title: String) -> some View {
        StoryChoiceButton(
            title: title,
            selected: draft.minutes == minutes,
            onDark: false,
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
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum StoryType {
    static func headline(large: Bool) -> Font {
        .system(large ? .largeTitle : .title, design: .serif).weight(.semibold)
    }
}

private struct StorySampleCard: View {
    var sample: SampleDetour

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Image(Theme.photoName(for: sample.category))
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 148)
                    .clipped()
                    .accessibilityHidden(true)
                LinearGradient(
                    colors: [Theme.forest.opacity(0), Theme.forest.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Example")
                        .font(.caption.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(Theme.lime)
                    Text(sample.title)
                        .font(.system(.title3, design: .serif).weight(.semibold))
                        .foregroundStyle(Theme.canvas)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(StoryLogic.minutesLabel(sample.minutes))
                    .font(Theme.body(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.forest)
                Text(sample.summary)
                    .font(Theme.body())
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.canvas)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous)
                .stroke(Theme.forest.opacity(0.16), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("sample-quest-preview")
        .accessibilityLabel("Example detour, \(sample.title), \(StoryLogic.minutesLabel(sample.minutes)). \(sample.summary)")
    }
}

private struct StoryPayoffNumber: View {
    var value: Double
    var format: (Double) -> String
    var reduceMotion: Bool
    var play: Bool
    var delay: Double
    @State private var shown: Double = 0
    @State private var started = false

    var body: some View {
        StoryCountingText(value: shown, format: format)
            .font(.system(size: 64, weight: .semibold, design: .serif))
            .foregroundStyle(Theme.lime)
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .onAppear { startIfNeeded() }
            .onChange(of: play) { _, _ in startIfNeeded() }
            .onChange(of: value) { _, _ in
                started = false
                startIfNeeded()
            }
    }

    private func startIfNeeded() {
        guard play else {
            if !started { shown = 0 }
            return
        }
        if started {
            shown = value
            return
        }
        started = true
        if reduceMotion {
            shown = value
            return
        }
        shown = 0
        withAnimation(.easeOut(duration: 0.9).delay(delay)) {
            shown = value
        }
    }
}

private struct StoryCountingText: View, Animatable {
    var value: Double
    var format: (Double) -> String

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(format(value))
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
    var firstName: String
    var onTakeDetour: () -> Void
    var onSeeIntro: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            StoryScenery(
                progress: StoryPage.launch.progress,
                isAnimating: scenePhase == .active,
                reduceMotion: reduceMotion
            )
            StoryPalette.sceneColor(progress: StoryPage.launch.progress)
                .opacity(0.86)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) {
                StoryWordmark(light: false, hidePeriod: false, onPeriodCenter: { _ in })
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, Theme.rhythm)
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                        StoryHeadlineText(
                            text: StoryLogic.welcomeBackHeadline(firstName: firstName),
                            large: true,
                            color: Theme.forest
                        )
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
