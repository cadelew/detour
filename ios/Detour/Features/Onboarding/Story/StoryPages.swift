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
    var nameFocused: FocusState<StoryPage?>.Binding
    var onNameSubmit: () -> Void

    private var onDark: Bool { page.usesDarkChrome }
    private var ink: Color { onDark ? Theme.canvas : Theme.plum }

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
        case .landing:
            landing
        case .alienName:
            alienName
        case .alienReaction:
            alienReaction
        case .name:
            name
        case .greeting:
            greeting
        case .guide:
            guide
        case .gettingToKnow:
            gettingToKnow
        case .scroll:
            scroll
        case .age:
            age
        case .payoff:
            payoff
        case .promise:
            promise
        case .reality:
            reality
        case .sideQuest:
            sideQuest
        case .blocker:
            blocker
        case .reflection:
            reflection
        case .cravings:
            cravings
        case .length:
            length
        case .tinyDetour:
            tinyDetour
        case .found:
            found
        case .pace:
            pace
        case .pledge:
            pledge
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
                        StoryHeadlineText(text: "Hey.", large: true, color: Theme.ink)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            StoryHeadlineText(text: "Fancy a", large: true, color: Theme.ink)
                            LimeHighlight(text: "detour?", font: StoryType.headline(large: true))
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focusedPage, equals: .welcome)
                    .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
                    .storyWelcomeEntrance(play: playWelcomeEntrance, entered: welcomeEntered, reduceMotion: reduceMotion, delay: 0)
                    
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
            header("And what should \(draft.companion.displayName) call you?", large: false)
            nameField("Your first name", text: $draft.firstName, page: .name, identifier: "story-first-name")
                .textContentType(.givenName)
                .accessibilityHint("Optional")
                .onChange(of: draft.firstName) { _, newValue in
                    let clipped = StoryLogic.clippedFirstNameInput(newValue)
                    if clipped != newValue { draft.firstName = clipped }
                }
            nameWarning(draft.firstName)
            company(height: 300)
        }
    }

    private var alienReaction: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            StoryNameReaction(companion: draft.companion, active: active)
                .id(draft.companion.trimmedName)
                .padding(.top, Theme.rhythm * 4)
                .storyShift(distance: distance, width: pageWidth, factor: 1.2, reduceMotion: reduceMotion)
        }
    }

    private var greeting: some View {
        VStack(spacing: 4) {
            StorySpeech(text: StoryLogic.greetingLine(firstName: draft.firstName))
                .accessibilityFocused($focusedPage, equals: .greeting)
            PokeableAlien(companion: draft.companion, height: 320, cheering: active)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Theme.rhythm * 4)
        .storyShift(distance: distance, width: pageWidth, factor: 1.2, reduceMotion: reduceMotion)
    }

    private var gettingToKnow: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("\(draft.companion.displayName) would now like to get to know you!", large: true)
            company(height: 260)
        }
    }

    private var reality: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Unfortunately, you can't do that. But you can always focus on what happens next.", large: true)
            company(height: 220)
        }
    }

    private var sideQuest: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Be honest. Do you side quest much?", large: false)
            VStack(spacing: Theme.rhythm) {
                ForEach(SideQuestHabit.allCases) { option in
                    StoryChoiceButton(title: option.title, selected: draft.sideQuest == option, onDark: false, identifier: "story-sidequest-\(option.rawValue)") {
                        draft.sideQuest = option
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
            company(height: 200)
        }
    }

    @ViewBuilder
    private func nameWarning(_ name: String) -> some View {
        if !NameFilter.isAllowed(name) {
            Text(NameFilter.rejection)
                .font(Theme.body(.headline))
                .foregroundStyle(Theme.berry)
                .accessibilityIdentifier("story-name-warning")
        }
    }

    private var active: Bool { abs(distance) < 0.45 }

    private var landing: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(draft.arrived ? "It's an alien! It's never seen Earth." : "Something is landing.", large: false)
            StoryLanding(companion: draft.companion, arrived: $draft.arrived, active: active)
                .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var alienName: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("You can't say its name. Give it an Earth one.", large: false)
            nameField("Alien name", text: $draft.companion.name, page: .alienName, identifier: "story-alien-name")
                .onChange(of: draft.companion.name) { _, newValue in
                    if newValue.count > Companion.nameLimit { draft.companion.name = String(newValue.prefix(Companion.nameLimit)) }
                }
            Button {
                draft.companion.name = Companion.suggestion(besides: draft.companion.name)
                Haptics.tick()
            } label: {
                Label("Suggest one", systemImage: "dice").buttonFace(.white)
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityIdentifier("story-alien-dice")
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
            nameWarning(draft.companion.name)
            company(height: 280)
        }
    }

    private func nameField(_ prompt: String, text: Binding<String>, page: StoryPage, identifier: String) -> some View {
        TextField(prompt, text: text)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.continue)
            .focused(nameFocused, equals: page)
            .font(Theme.body(.title3))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.margin)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Theme.canvas)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .accessibilityIdentifier(identifier)
            .accessibilityLabel(prompt)
            .onSubmit(onNameSubmit)
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("You're its guide now.", large: false)
            StoryVisitorPass(companion: draft.companion, guide: StoryLogic.displayFirstName(draft.firstName), active: active)
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
        }
    }

    private var tinyDetour: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Find something round and show \(draft.companion.displayName).", large: false)
            StoryTinyDetour(companion: draft.companion, find: $draft.find, active: active)
                .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var found: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(StoryLogic.foundLine(draft.find, companion: draft.companion), large: false)
            StoryCelebration(companion: draft.companion, active: active)
                .storyShift(distance: distance, width: pageWidth, factor: 1.4, reduceMotion: reduceMotion)
        }
    }

    private var pace: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("How often will you show \(draft.companion.displayName) around?", large: false)
            VStack(spacing: Theme.rhythm) {
                ForEach(DetourPace.allCases) { option in
                    StoryChoiceButton(title: option.title, selected: draft.pace == option, onDark: false, identifier: "story-pace-\(option.rawValue)") {
                        // A new answer is a new promise.
                        if draft.pace != option { draft.pledged = false }
                        draft.pace = option
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
            company(height: 170)
        }
    }

    private var pledge: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Make \(draft.companion.displayName) a promise.", large: false)
            Text("“\(StoryLogic.pledgeLine(pace: draft.pace, companion: draft.companion))”")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .paperCard()
                .storyShift(distance: distance, width: pageWidth, factor: 1.12, reduceMotion: reduceMotion)
            StoryPledgeButton(pledged: $draft.pledged)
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
            Text("Believe it or not, that's:")
                .font(Theme.title(.title))
                .foregroundStyle(Theme.canvas)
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
        .accessibilityLabel("Believe it or not, that's \(StoryLogic.formattedHours(hours)) hours a year, \(days) days a year, and \(StoryLogic.formattedYears(life.value)) \(life.unit).")
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($focusedPage, equals: .payoff)
        .task(id: active) {
            // Ticks along with the numbers, then lands with the last one.
            guard active else { return }
            for _ in 0..<11 {
                Haptics.tick()
                try? await Task.sleep(for: .seconds(0.1))
                guard !Task.isCancelled else { return }
            }
            Haptics.thud()
        }
    }

    private var promise: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Don't you wish you could get some of that time back?", large: true)
            company(height: 200)
        }
    }

    private var blocker: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("What usually gets in the way?", large: false)
            VStack(spacing: Theme.rhythm) {
                ForEach(DetourBlocker.allCases) { option in
                    let selected = draft.blockers.contains(option)
                    StoryChoiceButton(
                        title: option.title,
                        selected: selected,
                        onDark: false,
                        enabled: selected || draft.blockers.count < OnboardingDraft.blockerLimit,
                        identifier: "story-blocker-\(option.rawValue)"
                    ) {
                        draft.toggleBlocker(option)
                    }
                }
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
        }
    }

    private var reflection: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header(StoryLogic.reflectionLine(blockers: draft.blockers, firstName: draft.firstName), large: true)
            company(height: 200)
        }
    }

    /// Your alien, to poke on the pages that are mostly words.
    private func company(height: CGFloat) -> some View {
        PokeableAlien(companion: draft.companion, height: height)
            .frame(maxWidth: .infinity)
            .padding(.top, 36)
            .storyShift(distance: distance, width: pageWidth, factor: 1.4, reduceMotion: reduceMotion)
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
                .font(Theme.title(.title))
                .foregroundStyle(Theme.canvas)
        }
        .storyShift(distance: distance, width: pageWidth, factor: 1.0, reduceMotion: reduceMotion)
    }

    private var cravings: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
            header("Let's show \(draft.companion.displayName) the new you. What would you like to see first?", large: false)
            StoryCravingGrid(draft: $draft)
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
            StoryChoiceButton(title: "Not sure yet", selected: draft.minutesUnsure, onDark: false, identifier: "story-minutes-unsure") {
                draft.minutesUnsure = true
                draft.minutes = Profile.defaults.minutes
            }
            .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
            Text("You can change this anytime.")
                .font(Theme.body())
                .foregroundStyle(Theme.plum)
                .frame(maxWidth: .infinity)
                .storyShift(distance: distance, width: pageWidth, factor: 1.24, reduceMotion: reduceMotion)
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
            selected: !draft.minutesUnsure && draft.minutes == minutes,
            onDark: false,
            identifier: "story-minutes-\(minutes)"
        ) {
            draft.minutesUnsure = false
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
            .font(.system(size: large ? largeSize : regularSize, weight: .black, design: .rounded))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum StoryType {
    static func headline(large: Bool) -> Font {
        Theme.title(large ? .largeTitle : .title)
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
            .font(.system(size: 64, weight: .black, design: .rounded))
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
            HStack(spacing: 10) {
                CategoryArt(category: interest)
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                Text(StoryLogic.cravingLabels[interest] ?? interest)
                    .font(Theme.title(.subheadline))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(selected ? Theme.lime : .white, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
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
    var companion: Companion?
    var onTakeDetour: () -> Void
    var onSeeIntro: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            StoryScenery(
                progress: StoryPage.guide.progress,
                isAnimating: scenePhase == .active,
                reduceMotion: reduceMotion
            )
            VStack(alignment: .leading, spacing: 0) {
                StoryWordmark(light: false, hidePeriod: false, onPeriodCenter: { _ in })
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, Theme.rhythm)
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                        StoryHeadlineText(
                            text: StoryLogic.welcomeBackHeadline(firstName: firstName),
                            large: true,
                            color: Theme.plum
                        )
                        .accessibilityAddTraits(.isHeader)
                    }
                    .padding(Theme.margin)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(alignment: .bottom, spacing: 14) {
                    if companion != nil {
                        PokeableAlien(companion: companion, height: 210)
                    } else {
                        PokeableAlien(alien: .oneEye, height: 110)
                        PokeableAlien(alien: .noodle, height: 160)
                        PokeableAlien(alien: .sunny, height: 126)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, Theme.margin)
                Button("Take a detour", action: onTakeDetour)
                    .buttonStyle(StoryPrimaryButtonStyle(onDark: false))
                    .accessibilityIdentifier("welcome-guided")
                    .padding(.horizontal, Theme.margin)
                Button("See the intro again", action: onSeeIntro)
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.plum)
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
