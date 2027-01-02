import SwiftUI

struct CrewAvailabilityView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let crewId: String

    private enum Mode: String, CaseIterable {
        case mine = "My times"
        case group = "Everyone"
    }

    private struct Drag {
        let anchor: TimeGrid.Cell
        let base: Set<TimeGrid.Cell>
        let on: Bool
    }

    @State private var grid = TimeGrid()
    @State private var mode = Mode.mine
    @State private var selected: Set<TimeGrid.Cell> = []
    @State private var saved: Set<TimeGrid.Cell> = []
    @State private var counts: [TimeGrid.Cell: Int] = [:]
    @State private var respondedCount = 0
    @State private var drag: Drag?
    @State private var isLoading = true
    @State private var isWorking = false
    @State private var message: String?
    /// Saving replaces the stored times, so nothing can be edited until we've seen them.
    @State private var loaded = false
    @State private var justSaved = false
    @State private var confirmDiscard = false

    private let hourWidth: CGFloat = 38

    private var dirty: Bool { loaded && selected != saved }

    var body: some View {
        VStack(spacing: 12) {
            Picker("View", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if let message {
                CrewBanner(text: message, retry: loaded ? nil : { Task { await load() } })
            }

            if isLoading {
                VStack(spacing: 12) {
                    SkeletonCard(height: 40)
                    SkeletonRows(count: 7, height: 40)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading times")
                Spacer()
            } else if loaded {
                VStack(spacing: 12) {
                    dayHeader
                    cells
                    footer
                }
                .entrance()
            } else {
                Spacer()
            }
        }
        .padding(CrewChrome.margin)
        .crewScreen()
        .navigationTitle("When are you free?")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(app.userId)-\(crewId)") { await load() }
        // Hiding the system button also turns off the swipe back, so unsaved times can't slip away.
        .navigationBarBackButtonHidden(dirty)
        .toolbar {
            if dirty {
                ToolbarItem(placement: .topBarLeading) {
                    Button { confirmDiscard = true } label: {
                        Image(systemName: "chevron.left")
                            .frame(minWidth: CrewChrome.target, minHeight: CrewChrome.target)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Back")
                }
            }
        }
        .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    private var dayHeader: some View {
        HStack(spacing: 3) {
            Color.clear.frame(width: hourWidth, height: 1)
            ForEach(Array(grid.days.enumerated()), id: \.offset) { _, day in
                VStack(spacing: 0) {
                    Text(day, format: .dateTime.weekday(.abbreviated)).font(Theme.body(.caption2).weight(.bold))
                    Text(day, format: .dateTime.day()).font(Theme.body(.callout).weight(.bold))
                }
                .foregroundStyle(Theme.plum)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var cells: some View {
        GeometryReader { geometry in
            let rowHeight = geometry.size.height / CGFloat(TimeGrid.hours.count)
            let columnWidth = (geometry.size.width - hourWidth) / CGFloat(TimeGrid.dayCount)
            VStack(spacing: 0) {
                ForEach(Array(TimeGrid.hours.enumerated()), id: \.offset) { row, hour in
                    HStack(spacing: 0) {
                        Text(hourLabel(hour))
                            .font(Theme.body(.caption2))
                            .foregroundStyle(Theme.inkSoft)
                            .frame(width: hourWidth, alignment: .leading)
                        ForEach(0..<TimeGrid.dayCount, id: \.self) { day in
                            cellView(TimeGrid.Cell(day: day, row: row))
                                .padding(1.5)
                                .frame(width: columnWidth, height: rowHeight)
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard mode == .mine, !isWorking else { return }
                        let column = Int((value.location.x - hourWidth) / columnWidth)
                        let row = Int(value.location.y / rowHeight)
                        let cell = TimeGrid.Cell(
                            day: min(max(column, 0), TimeGrid.dayCount - 1),
                            row: min(max(row, 0), TimeGrid.hours.count - 1)
                        )
                        if drag == nil {
                            guard value.startLocation.x >= hourWidth else { return }
                            drag = Drag(anchor: cell, base: selected, on: !selected.contains(cell))
                        }
                        if let drag {
                            selected = TimeGrid.paint(drag.base, from: drag.anchor, to: cell, on: drag.on)
                        }
                    }
                    .onEnded { _ in drag = nil }
            )
            .sensoryFeedback(.selection, trigger: selected)
        }
    }

    private func cellView(_ cell: TimeGrid.Cell) -> some View {
        let open = grid.interval(cell)
        let count = counts[cell] ?? 0
        let isMine = selected.contains(cell)
        let fill: Color = if open == nil {
            Theme.inkSoft.opacity(0.06)
        } else if mode == .mine {
            isMine ? Theme.plum : Theme.plum.opacity(0.1)
        } else {
            count == 0 ? Theme.plum.opacity(0.1) : Theme.plum.opacity(0.25 + 0.75 * Double(count) / Double(max(respondedCount, 2)))
        }
        return RoundedRectangle(cornerRadius: 6)
            .fill(fill)
            .overlay {
                if mode == .group, count > 0 {
                    Text("\(count)").font(Theme.body(.caption2).weight(.bold)).foregroundStyle(.white)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(open.map { CrewDate.displayDateTime($0.start) } ?? "Past")
            .accessibilityValue(mode == .mine ? (isMine ? "Free" : "Not marked") : "\(count) free")
            .accessibilityAddTraits(mode == .mine && open != nil ? .isButton : [])
            .accessibilityAction {
                guard mode == .mine, open != nil, !isWorking else { return }
                selected.formSymmetricDifference([cell])
            }
            .accessibilityHidden(open == nil)
    }

    @ViewBuilder
    private var footer: some View {
        if mode == .mine {
            HStack(spacing: 10) {
                CrewSecondaryButton(title: "Use calendar", enabled: !isWorking) {
                    Task { await fillFromCalendar() }
                }
                CrewPrimaryButton(
                    title: isWorking ? "Saving…" : justSaved && !dirty ? "Saved ✓" : "Save",
                    enabled: !isWorking && (dirty || justSaved)
                ) {
                    guard dirty else { return }
                    Task { await save() }
                }
            }
        } else {
            Text(respondedCount < 2 ? "Waiting for one more person" : "\(respondedCount) people added times")
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .frame(minHeight: CrewChrome.target)
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return "\(twelve)\(hour < 12 ? "a" : "p")"
    }

    @MainActor
    private func load() async {
        // Coming back to the page must not paint over unsaved times.
        if !dirty {
            isLoading = !loaded
            message = nil
            do {
                let grant = try await CrewAPI.availability(api: app.api, crewId: crewId)
                grid = TimeGrid()
                saved = grid.cells(coveredBy: grant.intervals)
                selected = saved
                loaded = true
            } catch {
                message = CrewFailure.from(error).message
                isLoading = false
                return
            }
        }
        do {
            try await loadCounts()
            message = nil
        } catch {
            message = CrewFailure.from(error).message
        }
        isLoading = false
    }

    @MainActor
    private func loadCounts() async throws {
        let open = grid.openCells
        guard !open.isEmpty else { return }
        let wanted = open.compactMap { cell in
            grid.interval(cell).map { TimeIntervalDTO(start: CrewDate.format($0.start), end: CrewDate.format($0.end)) }
        }
        let overlap = try await CrewAPI.overlap(api: app.api, crewId: crewId, cells: wanted)
        counts = Dictionary(uniqueKeysWithValues: zip(open, overlap.counts))
        respondedCount = overlap.respondedCount
    }

    @MainActor
    private func fillFromCalendar() async {
        let open = grid.openCells.compactMap(grid.interval)
        guard let start = open.map(\.start).min(), let end = open.map(\.end).max() else { return }
        guard let busy = await app.calendarAvailability.busySpans(in: DateInterval(start: start, end: end)) else {
            message = "Calendar access is off. Turn it on in the Settings app."
            return
        }
        message = nil
        selected = grid.cells(freeOf: busy)
    }

    @MainActor
    private func save() async {
        guard loaded else { return }
        // Rebuilt at save time so an hour that has just passed isn't sent.
        grid = TimeGrid()
        let ranges = grid.ranges(for: selected)
        guard ranges.count <= CrewLogic.intervalMax else {
            message = "That's too many separate blocks. Join a few up."
            return
        }
        isWorking = true
        message = nil
        do {
            if ranges.isEmpty {
                _ = try await CrewAPI.revokeAvailability(api: app.api, crewId: crewId)
            } else {
                _ = try await CrewAPI.putAvailability(api: app.api, crewId: crewId, intervals: ranges)
            }
            selected = selected.filter { grid.interval($0) != nil }
            saved = selected
            showSaved()
            app.invalidate()
            try await loadCounts()
        } catch {
            message = CrewFailure.from(error).message
        }
        isWorking = false
    }

    @MainActor
    private func showSaved() {
        Haptics.success()
        AccessibilityNotification.Announcement("Saved").post()
        justSaved = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            justSaved = false
        }
    }
}
