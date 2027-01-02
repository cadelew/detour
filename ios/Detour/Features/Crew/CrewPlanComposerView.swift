import SwiftUI

struct CrewPlanComposerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let crewId: String

    @State private var crew: Crew?
    @State private var minutes = 60
    @State private var suggestions: SuggestionsResponse?
    @State private var selectedStart: Date?
    @State private var optionFields = ["", ""]
    @State private var understoodInference = false
    @State private var isLoading = true
    @State private var isFinding = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var actionMessage: String?
    @State private var manualStart = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CrewEyebrow(text: "Planning")
                CrewTitle(text: isOwner ? "Make a plan" : "See overlap", size: .title)
                CrewMutedText(text: "Suggestions use opted-in ranges only. Missing or expired availability never counts as free.")
                content
            }
            .padding(CrewChrome.margin)
        }
        .crewScreen()
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(app.userId)-\(app.revision)") { await loadCrew() }
        .onAppear {
            resetManualStart()
            if selectedStart == nil {
                selectedStart = CrewDate.roundUpToUTCQuarter(manualStart)
            }
        }
    }

    private var isOwner: Bool {
        guard let crew else { return false }
        return CrewLogic.canCreatePlan(crew, userId: app.userId)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && crew == nil {
            VStack(alignment: .leading, spacing: 20) {
                SkeletonCard(height: Theme.target)
                SkeletonCard(height: 180)
                SkeletonCard(height: 52)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading crew")
        } else if let errorMessage, crew == nil {
            CrewBanner(text: errorMessage) {
                Task { await loadCrew() }
            }
        } else {
            durationPicker.entrance(0)
            inferenceGate.entrance(1)
            findButton.entrance(2)
            suggestionsBlock
            if isOwner {
                composer.entrance(3)
            } else {
                CrewMutedText(text: "Only the host can open a poll. You can still review overlap after crewmates opt in.")
            }
            if let actionMessage {
                CrewBanner(text: actionMessage)
            }
        }
    }

    private var durationPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Duration")
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                ForEach(CrewDate.allowedDurations, id: \.self) { value in
                    ChipButton(title: "\(value)m", selected: minutes == value) {
                        minutes = value
                        suggestions = nil
                    }
                    .accessibilityLabel("\(value) minutes")
                }
            }
        }
    }

    private var inferenceGate: some View {
        CrewCard {
            Text("Before you look")
                .font(Theme.title(.headline))
                .foregroundStyle(Theme.plum)
            CrewMutedText(text: "A short list of overlapping times can imply when other members are free. Continue only if that inference is acceptable in this crew.")
            Toggle(isOn: $understoodInference) {
                Text("I understand small-group inference")
                    .font(Theme.body(.subheadline))
                    .foregroundStyle(Theme.ink)
            }
            .tint(Theme.plum)
            .frame(minHeight: CrewChrome.target)
        }
    }

    private var findButton: some View {
        CrewPrimaryButton(
            title: isFinding ? "Looking…" : "Find overlap",
            enabled: understoodInference && !isFinding
        ) {
            Task { await findOverlap() }
        }
    }

    @ViewBuilder
    private var suggestionsBlock: some View {
        if let suggestions {
            CrewCard {
                Text("\(suggestions.respondedCount) of \(suggestions.memberCount) opted in")
                    .font(Theme.body(.body).weight(.semibold))
                    .foregroundStyle(Theme.ink)
                CrewMutedText(text: "Counts are aggregate. Individual ranges stay hidden.")
            }
            if suggestions.slots.isEmpty {
                CrewEmptyState(
                    title: "No overlap",
                    detail: "Nobody shares a full \(minutes)-minute window yet. Ask crewmates to opt in, or pick a time by hand if you host."
                )
            } else {
                ForEach(suggestions.slots, id: \.self) { slot in
                    slotButton(slot)
                }
            }
        }
    }

    private func slotButton(_ slot: Slot) -> some View {
        let chosen = isOwner && selectedStart == CrewDate.parse(slot.start)
        return Button {
            if let start = CrewDate.parse(slot.start) {
                selectedStart = start
                manualStart = start
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: CrewChrome.rhythm) {
                    Text(CrewDate.displayRange(start: slot.start, end: slot.end))
                        .font(Theme.title(.title3))
                        .foregroundStyle(Theme.plum)
                    CrewMutedText(text: "\(slot.freeCount) people free for the whole slot")
                }
                if chosen {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Theme.body(.title2))
                        .foregroundStyle(Theme.plum)
                        .accessibilityHidden(true)
                }
            }
            .paperCard(chosen ? Theme.lime : .white)
        }
        .buttonStyle(SquishButtonStyle())
        .disabled(!isOwner)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityHint(isOwner ? "Selects this time for the poll" : "Overlap suggestion")
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Open a poll")
            CrewCard {
                DatePicker(
                    "Manual start",
                    selection: $manualStart,
                    in: startBounds,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .environment(\.timeZone, .autoupdatingCurrent)
                .frame(minHeight: CrewChrome.target)
                .onChange(of: manualStart) { _, newValue in
                    selectedStart = CrewDate.roundUpToUTCQuarter(newValue)
                }
                CrewMutedText(text: selectedStartLabel)
            }
            ForEach(optionFields.indices, id: \.self) { index in
                CrewField(
                    title: "Option \(index + 1)",
                    text: optionText(index),
                    prompt: "Place or activity"
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
            HStack(spacing: 10) {
                if optionFields.count < CrewLogic.optionMax {
                    CrewSecondaryButton(title: "Add option") {
                        withAnimation(optionAnimation) { optionFields.append("") }
                    }
                }
                if optionFields.count > CrewLogic.optionMin {
                    CrewSecondaryButton(title: "Remove last") {
                        withAnimation(optionAnimation) { _ = optionFields.removeLast() }
                    }
                }
            }
            CrewPrimaryButton(
                title: isSaving ? "Opening poll…" : "Open poll",
                enabled: canCreate && !isSaving
            ) {
                Task { await createPlan() }
            }
        }
    }

    private var optionAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.2)
    }

    /// A row on its way out still reads its text, so the index is checked.
    private func optionText(_ index: Int) -> Binding<String> {
        Binding(
            get: { optionFields.indices.contains(index) ? optionFields[index] : "" },
            set: { if optionFields.indices.contains(index) { optionFields[index] = $0 } }
        )
    }

    private var startBounds: ClosedRange<Date> {
        let now = Date()
        return CrewDate.nextQuarterUTC(from: now)...CrewDate.horizonEnd(from: now)
    }

    private var selectedStartLabel: String {
        if let selectedStart {
            return "Poll starts \(CrewDate.displayDateTime(selectedStart))"
        }
        return "Pick a suggested slot or a manual start."
    }

    private var canCreate: Bool {
        selectedStart != nil && CrewLogic.validatedPlanOptions(optionFields) != nil
    }

    private func resetManualStart() {
        let start = CrewDate.nextQuarterUTC(from: Date()).addingTimeInterval(60 * 60)
        manualStart = start
    }

    @MainActor
    private func loadCrew() async {
        isLoading = crew == nil
        do {
            crew = try await CrewAPI.get(api: app.api, id: crewId)
            errorMessage = nil
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func findOverlap() async {
        isFinding = true
        actionMessage = nil
        do {
            suggestions = try await CrewAPI.suggestions(api: app.api, crewId: crewId, minutes: minutes)
            isFinding = false
        } catch {
            isFinding = false
            actionMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func createPlan() async {
        guard let selectedStart,
              let options = CrewLogic.validatedPlanOptions(optionFields)
        else { return }
        let snapped = CrewDate.roundUpToUTCQuarter(selectedStart)
        if let message = CrewLogic.planStartValidationMessage(start: snapped, minutes: minutes, now: Date()) {
            actionMessage = message
            return
        }
        isSaving = true
        actionMessage = nil
        do {
            _ = try await CrewAPI.createPlan(
                api: app.api,
                crewId: crewId,
                start: CrewDate.format(snapped),
                minutes: minutes,
                options: options
            )
            isSaving = false
            Haptics.success()
            app.invalidate()
            dismiss()
        } catch {
            isSaving = false
            actionMessage = CrewFailure.from(error).message
        }
    }
}
