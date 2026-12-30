import SwiftUI

private enum WelcomeStage: Equatable {
    case landing
    case guided
    case quick
    case login
}

struct WelcomeFlowView: View {
    @Environment(AppModel.self) private var app
    @State private var stage: WelcomeStage = .landing
    @State private var localError: String?

    var body: some View {
        @Bindable var app = app
        Group {
            switch stage {
            case .landing:
                WelcomeLandingView(
                    onTakeDetour: {
                        app.onboardingDraft = .fresh(route: .guided)
                        stage = .guided
                    }
                )
            case .guided:
                GuidedOnboardingView(
                    draft: $app.onboardingDraft,
                    onFinished: { stage = .login }
                )
            case .quick:
                QuickOnboardingView(
                    draft: $app.onboardingDraft,
                    onContinue: { stage = .login }
                )
            case .login:
                PersonaGateView(
                    adult: $app.onboardingDraft.adultAffirmed,
                    persona: $app.onboardingDraft.persona,
                    busy: app.isBusy,
                    error: localError ?? app.lastError,
                    onBack: { stage = backFromLogin },
                    onStart: { Task { await start() } }
                )
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
    }

    private var backFromLogin: WelcomeStage {
        switch app.onboardingDraft.route {
        case .guided: return .guided
        case .quick: return .quick
        }
    }

    private func start() async {
        localError = nil
        guard app.onboardingDraft.adultAffirmed else {
            localError = "Confirm you are 18 or older to continue."
            return
        }
        do {
            try await app.login(persona: app.onboardingDraft.persona, adult: true)
        } catch {
            localError = app.lastError ?? error.localizedDescription
        }
    }
}

struct WelcomeLandingView: View {
    var onTakeDetour: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                DetourWordmark(size: .title)

                Image("DetourHero")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 280, maxHeight: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Make today")
                        .font(Theme.display())
                        .foregroundStyle(Theme.ink)
                    LimeHighlight(text: "a detour.")
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, Theme.rhythm)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            Button("Take a detour", action: onTakeDetour)
                .buttonStyle(LandingPillButtonStyle())
                .accessibilityIdentifier("welcome-guided")
                .padding(.horizontal, Theme.margin)
                .padding(.top, Theme.rhythm)
                .padding(.bottom, Theme.margin)
        }
        .background(Theme.canvas.ignoresSafeArea())
    }
}

struct GuidedOnboardingView: View {
    @Binding var draft: OnboardingDraft
    var onFinished: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            onboardingHeader(title: "Guided")
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                    progress
                    switch draft.guidedStep {
                    case .interests:
                        interestsStep
                    case .duration:
                        durationStep
                    case .reclaim:
                        reclaimStep
                    }
                }
                .padding(Theme.margin)
            }
            footer
        }
        .background(Theme.canvas.ignoresSafeArea())
    }

    private var progress: some View {
        Text(stepLabel)
            .font(Theme.body(.footnote).weight(.semibold))
            .foregroundStyle(Theme.forest)
            .accessibilityLabel(stepLabel)
    }

    private var stepLabel: String {
        switch draft.guidedStep {
        case .interests: return "Step 1 of 3 · What sounds good?"
        case .duration: return "Step 2 of 3 · How long is a detour?"
        case .reclaim: return "Step 3 of 3 · Optional time tradeoff"
        }
    }

    private var interestsStep: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            Text("Pick a few sparks")
                .font(Theme.display(.title))
                .foregroundStyle(Theme.ink)
            Text("Choose 3 to 5.")
                .font(Theme.body())
                .foregroundStyle(Theme.inkSoft)
            FlowInterestChips(selection: $draft.interests)
        }
    }

    private var durationStep: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            Text("A window that fits")
                .font(Theme.display(.title))
                .foregroundStyle(Theme.ink)
            Text("This is the length Detour will look for. You can change it later.")
                .font(Theme.body())
                .foregroundStyle(Theme.inkSoft)
            HStack(spacing: Theme.rhythm) {
                ForEach(Profile.minuteChoices, id: \.self) { minutes in
                    Button("\(minutes)m") {
                        draft.minutes = minutes
                    }
                    .font(Theme.body(.subheadline).weight(.semibold))
                    .foregroundStyle(draft.minutes == minutes ? Theme.forest : Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: Theme.target)
                    .background(draft.minutes == minutes ? Theme.lime : Theme.canvasMuted)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("\(minutes) minutes")
                    .accessibilityAddTraits(draft.minutes == minutes ? .isSelected : [])
                }
            }
        }
    }

    private var reclaimStep: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            Text("Trade a little phone time?")
                .font(Theme.display(.title))
                .foregroundStyle(Theme.ink)
            Text("Optional. Type your own daily phone minutes if you want. Detour does not read Screen Time or guess your usage.")
                .font(Theme.body())
                .foregroundStyle(Theme.inkSoft)

            FieldLabel(text: "Daily phone minutes, if you want to enter them")
            TextField(
                "e.g. 90",
                text: Binding(
                    get: { draft.phoneMinutes.map(String.init) ?? "" },
                    set: { raw in
                        let digits = raw.filter(\.isNumber)
                        draft.setPhoneMinutes(digits.isEmpty ? nil : Int(digits))
                    }
                )
            )
            .keyboardType(.numberPad)
            .font(Theme.body())
            .padding(.horizontal, Theme.margin)
            .frame(minHeight: Theme.target)
            .background(Color.white.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityIdentifier("phone-minutes")
            .accessibilityLabel("Daily phone minutes")

            if let phone = draft.phoneMinutes, phone > 0 {
                Text("Minutes to reclaim: \(draft.reclaimedMinutes)")
                    .font(Theme.body())
                    .foregroundStyle(Theme.ink)
                Slider(
                    value: Binding(
                        get: { Double(draft.reclaimedMinutes) },
                        set: { draft.setReclaimedMinutes(Int($0.rounded())) }
                    ),
                    in: 0...Double(phone),
                    step: 5
                )
                .tint(Theme.forest)
                .accessibilityIdentifier("reclaim-slider")
                .accessibilityLabel("Minutes to reclaim")
                .accessibilityValue("\(draft.reclaimedMinutes) minutes")

                if let fit = OnboardingLogic.weeklyQuestFit(
                    reclaimedMinutes: draft.reclaimedMinutes,
                    durationMinutes: draft.minutes,
                    phoneMinutes: phone
                ) {
                    Text("If you reclaimed that time, about \(fit) \(draft.minutes)-minute quests could fit in a week. This uses only the numbers you typed.")
                        .font(Theme.body(.callout))
                        .foregroundStyle(Theme.forest)
                        .accessibilityIdentifier("weekly-fit")
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: Theme.rhythm) {
            Button("Continue") {
                advance()
            }
            .buttonStyle(PrimaryButtonStyle(enabled: canAdvance))
            .disabled(!canAdvance)
            .accessibilityIdentifier("onboarding-continue")

            if draft.guidedStep != .interests {
                Button("Back") { retreat() }
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.forest)
                    .frame(minHeight: Theme.target)
            }
        }
        .padding(Theme.margin)
        .background(Theme.canvas)
    }

    private var canAdvance: Bool {
        switch draft.guidedStep {
        case .interests: return draft.canContinueInterests
        case .duration, .reclaim: return true
        }
    }

    private func advance() {
        switch draft.guidedStep {
        case .interests: draft.guidedStep = .duration
        case .duration: draft.guidedStep = .reclaim
        case .reclaim: onFinished()
        }
    }

    private func retreat() {
        switch draft.guidedStep {
        case .duration: draft.guidedStep = .interests
        case .reclaim: draft.guidedStep = .duration
        case .interests: break
        }
    }
}

struct QuickOnboardingView: View {
    @Binding var draft: OnboardingDraft
    var onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            onboardingHeader(title: "Quick")
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                    Text("One summary")
                        .font(Theme.display(.title))
                        .foregroundStyle(Theme.ink)
                    Text("Adjust anything that feels off.")
                        .font(Theme.body())
                        .foregroundStyle(Theme.inkSoft)
                    FlowInterestChips(selection: $draft.interests)
                    HStack(spacing: Theme.rhythm) {
                        ForEach(Profile.minuteChoices, id: \.self) { minutes in
                            Button("\(minutes)m") { draft.minutes = minutes }
                                .font(Theme.body(.subheadline).weight(.semibold))
                                .foregroundStyle(draft.minutes == minutes ? Theme.forest : Theme.ink)
                                .frame(maxWidth: .infinity, minHeight: Theme.target)
                                .background(draft.minutes == minutes ? Theme.lime : Theme.canvasMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    Button("Continue", action: onContinue)
                        .buttonStyle(PrimaryButtonStyle(enabled: draft.canContinueInterests))
                        .disabled(!draft.canContinueInterests)
                        .accessibilityIdentifier("onboarding-continue")
                }
                .padding(Theme.margin)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
    }
}

struct OnboardingCompletionView: View {
    @Environment(AppModel.self) private var app
    @State private var saving = false
    @State private var localError: String?
    @State private var handleDraft = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                DetourWordmark()
                Text(app.pendingHandleEdit ? "Pick a handle" : "Saving your first detour")
                    .font(Theme.display())
                    .foregroundStyle(Theme.ink)

                if let error = localError ?? app.lastError {
                    StatusBanner(kind: .failure, text: error)
                }

                if app.pendingHandleEdit {
                    Text("That handle is taken. Choose another 3–20 character handle to finish.")
                        .font(Theme.body())
                        .foregroundStyle(Theme.inkSoft)
                    EditorialField(title: "Handle", text: $handleDraft, prompt: "alex")
                    Button(saving ? "Saving…" : "Save handle") {
                        Task { await save(handle: handleDraft) }
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: !saving))
                    .disabled(saving)
                    .accessibilityIdentifier("save-profile")
                } else {
                    if saving {
                        ProgressView("Saving your preferences…")
                            .tint(Theme.forest)
                    }
                    Button(saving ? "Saving…" : "Try saving again") {
                        Task { await save(handle: nil) }
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: !saving))
                    .disabled(saving)
                    .accessibilityIdentifier("save-profile")
                }

                Button("Sign out") {
                    Task { await app.signOut() }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(Theme.margin)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .task {
            handleDraft = app.onboardingDraft.handle.isEmpty
                ? (app.persona?.suggestedHandle ?? "alex")
                : app.onboardingDraft.handle
            if !app.pendingHandleEdit {
                await save(handle: nil)
            }
        }
    }

    private func save(handle: String?) async {
        localError = nil
        saving = true
        defer { saving = false }
        if let handle {
            app.onboardingDraft.handle = handle
        }
        do {
            try await app.finishOnboardingSave()
        } catch {
            localError = app.lastError ?? error.localizedDescription
        }
    }
}

struct ReplayOnboardingView: View {
    @Environment(AppModel.self) private var app
    @State private var localError: String?
    @State private var saving = false

    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { app.cancelReplay() }
                    .font(Theme.body(.headline))
                    .foregroundStyle(Theme.forest)
                    .frame(minHeight: Theme.target)
                    .accessibilityIdentifier("replay-cancel")
                Spacer()
                DetourWordmark()
            }
            .padding(.horizontal, Theme.margin)

            if app.replayRoute == .quick {
                QuickOnboardingView(
                    draft: $app.onboardingDraft,
                    onContinue: { Task { await save() } }
                )
            } else {
                GuidedOnboardingView(
                    draft: $app.onboardingDraft,
                    onFinished: { Task { await save() } }
                )
            }

            if let error = localError ?? app.lastError {
                StatusBanner(kind: .failure, text: error)
                    .padding(Theme.margin)
            }
            if saving {
                ProgressView().tint(Theme.forest).padding(.bottom, Theme.margin)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
    }

    private func save() async {
        localError = nil
        saving = true
        defer { saving = false }
        do {
            try await app.finishOnboardingSave(origin: app.profile.origin)
        } catch {
            localError = app.lastError ?? error.localizedDescription
        }
    }
}

struct FlowInterestChips: View {
    @Binding var selection: [String]

    var body: some View {
        FlexibleChipWrap(options: Profile.interestChoices, selection: $selection, maxSelection: 5)
    }
}

@ViewBuilder
private func onboardingHeader(title: String) -> some View {
    HStack {
        Text(title)
            .font(Theme.title(.title3))
            .foregroundStyle(Theme.ink)
        Spacer()
        DetourWordmark()
    }
    .padding(.horizontal, Theme.margin)
    .padding(.top, Theme.rhythm)
}

struct ProfileForm: View {
    @Binding var draft: Profile
    var title: String
    var subtitle: String
    var submitTitle: String
    var error: String?
    var saving: Bool
    var onSubmit: () -> Void

    var body: some View {
        EditorialScreen(title: title) {
            Text(subtitle)
                .font(Theme.body())
                .foregroundStyle(Theme.inkSoft)

            if let error {
                StatusBanner(kind: .failure, text: error)
            }

            EditorialField(title: "Handle", text: $draft.handle, prompt: "alex")
            Text("3–20 characters: lowercase letters, numbers, underscore.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)

            VStack(alignment: .leading, spacing: Theme.rhythm) {
                FieldLabel(text: "Interests")
                Text("Pick 3 to 5.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
                FlowChips(
                    options: Profile.interestChoices,
                    selection: $draft.interests,
                    maxSelection: 5
                )
            }

            VStack(alignment: .leading, spacing: Theme.rhythm) {
                FieldLabel(text: "How much time do you have?")
                HStack(spacing: Theme.rhythm) {
                    ForEach(Profile.minuteChoices, id: \.self) { minutes in
                        Button("\(minutes)m") {
                            draft.minutes = minutes
                        }
                        .font(Theme.body(.subheadline).weight(.semibold))
                        .foregroundStyle(draft.minutes == minutes ? Theme.forest : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: Theme.target)
                        .background(draft.minutes == minutes ? Theme.lime : Theme.canvasMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel("\(minutes) minutes")
                        .accessibilityAddTraits(draft.minutes == minutes ? .isSelected : [])
                    }
                }
            }

            VStack(alignment: .leading, spacing: Theme.rhythm) {
                FieldLabel(text: "Budget")
                Text(budgetLabel)
                    .font(Theme.body())
                    .foregroundStyle(Theme.ink)
                Slider(
                    value: Binding(
                        get: { Double(draft.budgetCents) },
                        set: { draft.budgetCents = Int($0.rounded()) }
                    ),
                    in: 0...10_000,
                    step: 100
                )
                .tint(Theme.forest)
                .accessibilityLabel("Budget")
                .accessibilityValue(budgetLabel)
            }

            VStack(alignment: .leading, spacing: Theme.rhythm) {
                FieldLabel(text: "Travel radius")
                Text("\(draft.radiusM) meters")
                    .font(Theme.body())
                    .foregroundStyle(Theme.ink)
                Slider(
                    value: Binding(
                        get: { Double(draft.radiusM) },
                        set: { draft.radiusM = Int($0.rounded()) }
                    ),
                    in: 100...5_000,
                    step: 50
                )
                .tint(Theme.forest)
                .accessibilityLabel("Travel radius")
                .accessibilityValue("\(draft.radiusM) meters")
            }

            Toggle(isOn: $draft.stepFree) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Step-free routes only")
                        .font(Theme.body())
                        .foregroundStyle(Theme.ink)
                    Text("Manual preference. Detour does not request GPS.")
                        .font(Theme.body(.footnote))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .tint(Theme.forest)
            .frame(minHeight: Theme.target)

            if Profile.legacyOriginChoices.contains(draft.origin) {
                Text("This profile still uses the saved starting point “\(draft.origin)”. New quests use portable mode from this app.")
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.inkSoft)
            }

            Button(submitTitle, action: onSubmit)
                .buttonStyle(PrimaryButtonStyle(enabled: !saving))
                .disabled(saving)
                .accessibilityIdentifier("save-profile")
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var budgetLabel: String {
        if draft.budgetCents == 0 { return "Free only" }
        return String(format: "$%.2f", Double(draft.budgetCents) / 100)
    }
}

struct ChoiceRow: View {
    var title: String
    var subtitle: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.body(.headline))
                        .foregroundStyle(Theme.forest)
                    Text(subtitle)
                        .font(Theme.body(.footnote))
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(Theme.forest)
                    .accessibilityHidden(true)
            }
            .padding(Theme.margin)
            .frame(maxWidth: .infinity, minHeight: Theme.target, alignment: .leading)
            .background(selected ? Theme.lime.opacity(0.45) : Color.white.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }
}

struct FlowChips: View {
    var options: [String]
    @Binding var selection: [String]
    var maxSelection: Int

    var body: some View {
        FlexibleChipWrap(options: options, selection: $selection, maxSelection: maxSelection)
    }
}

struct FlexibleChipWrap: View {
    var options: [String]
    @Binding var selection: [String]
    var maxSelection: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.rhythm) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: Theme.rhythm) {
                    ForEach(row, id: \.self) { option in
                        chip(option)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var rows: [[String]] {
        stride(from: 0, to: options.count, by: 3).map { start in
            Array(options[start..<min(start + 3, options.count)])
        }
    }

    private func chip(_ option: String) -> some View {
        let selected = selection.contains(option)
        return Button(option.capitalized) {
            toggle(option)
        }
        .font(Theme.body(.subheadline).weight(.semibold))
        .foregroundStyle(selected ? Theme.forest : Theme.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: Theme.target)
        .background(selected ? Theme.lime : Theme.canvasMuted)
        .clipShape(Capsule())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "Removes this interest" : "Adds this interest")
    }

    private func toggle(_ option: String) {
        if let index = selection.firstIndex(of: option) {
            selection.remove(at: index)
        } else if selection.count < maxSelection {
            selection.append(option)
        }
    }
}

func validationMessage(for profile: Profile) -> String {
    if !profile.isHandleValid {
        return "Handle must be 3–20 characters using a–z, 0–9, or underscore."
    }
    if !(3...5).contains(profile.uniqueInterests.count) {
        return "Choose 3 to 5 unique interests."
    }
    if !Profile.originChoices.contains(profile.origin) {
        return "Choose a valid starting mode."
    }
    if !Profile.minuteChoices.contains(profile.minutes) {
        return "Choose 15, 30, 60, or 120 minutes."
    }
    if !(0...10_000).contains(profile.budgetCents) {
        return "Budget must be between $0 and $100."
    }
    if !(100...5_000).contains(profile.radiusM) {
        return "Radius must be between 100 and 5000 meters."
    }
    return "Complete every profile field before saving."
}
