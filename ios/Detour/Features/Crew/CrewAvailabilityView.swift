import SwiftUI

struct CrewAvailabilityView: View {
    @Environment(AppModel.self) private var app

    let crewId: String

    @State private var grant: Grant?
    @State private var drafts: [DraftInterval] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var staleMessage: String?
    @State private var actionMessage: String?
    @State private var understoodInference = false
    @State private var isWorking = false
    @State private var confirmRevoke = false
    @State private var editorStart = Date()
    @State private var editorEnd = Date()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CrewEyebrow(text: "Manual availability")
                CrewTitle(text: "Share free time", size: .title)
                CrewBodyText(text: "Enter ranges when you are free. Crew sharing stays manual and separate from personal calendar sync. Crewmates never see these ranges — only aggregate overlap.")
                inferenceCard
                content
            }
            .padding(CrewChrome.margin)
        }
        .crewScreen()
        .navigationTitle("Availability")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load(showSpinner: false) }
        .task(id: "\(app.userId)-\(app.revision)") { await load(showSpinner: grant == nil) }
        .onAppear { resetEditorDefaults() }
        .confirmationDialog("Stop sharing availability?", isPresented: $confirmRevoke, titleVisibility: .visible) {
            Button("Revoke availability", role: .destructive) {
                Task { await revoke() }
            }
            Button("Keep sharing", role: .cancel) {}
        } message: {
            Text("Your ranges leave this crew immediately. Suggestions will treat you as unknown, not free.")
        }
    }

    private var inferenceCard: some View {
        CrewCard {
            Text("Small groups can leak timing")
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Theme.forest)
            CrewMutedText(text: "With a few people, a suggested slot can imply when others are free. Only share times you are willing for crewmates to infer.")
            Toggle(isOn: $understoodInference) {
                Text("I understand overlap can imply someone else's free time")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
            }
            .tint(Theme.forest)
            .frame(minHeight: CrewChrome.target)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && grant == nil {
            CrewLoadingState(label: "Loading your ranges")
        } else if let errorMessage, grant == nil {
            CrewBanner(text: errorMessage) {
                Task { await load(showSpinner: true) }
            }
        } else {
            if let staleMessage {
                CrewBanner(text: staleMessage) {
                    Task { await load(showSpinner: false) }
                }
            }
            if let actionMessage {
                CrewBanner(text: actionMessage)
            }
            currentGrant
            editor
            saveControls
        }
    }

    @ViewBuilder
    private var currentGrant: some View {
        if let grant, CrewLogic.hasOptedIn(grant) {
            CrewCard {
                Text("Currently shared")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.forest)
                if let updatedAt = grant.updatedAt {
                    CrewMutedText(text: "Updated \(CrewDate.displayDateTime(updatedAt))")
                }
                ForEach(grant.intervals, id: \.self) { interval in
                    CrewMutedText(text: CrewDate.displayRange(start: interval.start, end: interval.end))
                }
            }
        } else if grant != nil {
            CrewEmptyState(
                title: "Not opted in",
                detail: "Add one or more ranges, then save to share them with this crew only."
            )
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            CrewEyebrow(text: "Ranges to save")
            if drafts.isEmpty {
                CrewMutedText(text: "No ranges in this draft yet.")
            } else {
                ForEach(drafts) { draft in
                    CrewCard {
                        Text(CrewDate.displayRange(start: draft.start, end: draft.end))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        CrewSecondaryButton(title: "Remove range", role: .destructive) {
                            drafts.removeAll { $0.id == draft.id }
                        }
                    }
                }
            }

            CrewCard {
                Text("Add a range")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                DatePicker(
                    "Starts",
                    selection: $editorStart,
                    in: editorBounds,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .environment(\.timeZone, .autoupdatingCurrent)
                .frame(minHeight: CrewChrome.target)
                DatePicker(
                    "Ends",
                    selection: $editorEnd,
                    in: editorBounds,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .environment(\.timeZone, .autoupdatingCurrent)
                .frame(minHeight: CrewChrome.target)
                CrewMutedText(text: "Times use your device zone, snap to 15-minute marks, and stay inside the next 7 days.")
                CrewSecondaryButton(title: "Add range", enabled: drafts.count < CrewLogic.intervalMax) {
                    addDraft()
                }
            }
        }
    }

    private var saveControls: some View {
        VStack(spacing: 10) {
            CrewPrimaryButton(
                title: isWorking ? "Saving…" : "Save and opt in",
                enabled: canSave
            ) {
                Task { await save() }
            }
            if grant.map(CrewLogic.hasOptedIn) == true {
                CrewSecondaryButton(title: "Revoke availability", role: .destructive, enabled: !isWorking) {
                    confirmRevoke = true
                }
            }
        }
    }

    private var editorBounds: ClosedRange<Date> {
        let now = Date()
        let start = CrewDate.nextQuarterUTC(from: now)
        let end = CrewDate.horizonEnd(from: now)
        return start...end
    }

    private var canSave: Bool {
        understoodInference && !drafts.isEmpty && !isWorking
    }

    private func resetEditorDefaults() {
        let start = CrewDate.nextQuarterUTC(from: Date())
        editorStart = start
        editorEnd = start.addingTimeInterval(60 * 60)
    }

    private func addDraft() {
        actionMessage = nil
        let start = CrewDate.roundUpToUTCQuarter(editorStart)
        var end = CrewDate.roundUpToUTCQuarter(editorEnd)
        if end <= start {
            end = start.addingTimeInterval(15 * 60)
        }
        let interval = TimeIntervalDTO(start: CrewDate.format(start), end: CrewDate.format(end))
        if let message = CrewLogic.intervalValidationMessage([interval], now: Date()) {
            actionMessage = message
            return
        }
        drafts.append(DraftInterval(start: interval.start, end: interval.end))
        editorStart = end
        editorEnd = end.addingTimeInterval(60 * 60)
    }

    @MainActor
    private func load(showSpinner: Bool) async {
        if showSpinner { isLoading = true }
        do {
            let loaded = try await CrewAPI.availability(api: app.api, crewId: crewId)
            grant = loaded
            if drafts.isEmpty {
                drafts = loaded.intervals.map { DraftInterval(start: $0.start, end: $0.end) }
            }
            errorMessage = nil
            staleMessage = nil
            isLoading = false
        } catch {
            let failure = CrewFailure.from(error)
            isLoading = false
            if grant != nil {
                staleMessage = "Couldn't refresh. Showing the last loaded ranges. \(failure.message)"
            } else {
                errorMessage = failure.message
            }
        }
    }

    @MainActor
    private func save() async {
        let intervals = drafts.map { TimeIntervalDTO(start: $0.start, end: $0.end) }
        if let message = CrewLogic.intervalValidationMessage(intervals, now: Date()) {
            actionMessage = message
            return
        }
        isWorking = true
        actionMessage = nil
        do {
            let saved = try await CrewAPI.putAvailability(api: app.api, crewId: crewId, intervals: intervals)
            grant = saved
            drafts = saved.intervals.map { DraftInterval(start: $0.start, end: $0.end) }
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func revoke() async {
        isWorking = true
        actionMessage = nil
        do {
            _ = try await CrewAPI.revokeAvailability(api: app.api, crewId: crewId)
            grant = CrewLogic.emptyGrant()
            drafts = []
            understoodInference = false
            isWorking = false
            app.invalidate()
        } catch {
            isWorking = false
            actionMessage = CrewFailure.from(error).message
        }
    }
}

private struct DraftInterval: Identifiable, Equatable {
    let id = UUID()
    var start: String
    var end: String
}
