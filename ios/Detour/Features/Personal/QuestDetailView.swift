import MapKit
import SwiftUI

struct QuestDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(CalendarAvailability.self) private var calendar
    @Environment(\.dismiss) private var dismiss
    @Environment(\.wall) private var wall
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var questId: String

    @State private var quest: Quest?
    @State private var active: QuestSession?
    @State private var loadError: String?
    @State private var unavailable = false
    @State private var accepting = false
    /// The short cheer between accepting and the session opening.
    @State private var cheering = false
    @State private var actionError: String?
    @State private var acceptedSession: QuestSession?
    @State private var loadedUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if quest == nil && loadError == nil && !unavailable {
                    SkeletonCard(height: 190)
                    SkeletonRows(count: 2)
                } else if unavailable && !cheering {
                    StatusPanel(
                        title: "This quest is no longer available",
                        message: loadError ?? "It no longer fits your current window or budget.",
                        retryTitle: "Back",
                        retry: { dismiss() }
                    )
                } else if let loadError, quest == nil {
                    StatusPanel(
                        title: "Couldn't open this quest",
                        message: loadError,
                        retry: { Task { await load() } }
                    )
                } else if let quest {
                    detail(quest)
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { acceptBar }
        .journalScreen()
        .navigationTitle("Quest")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $acceptedSession) { session in
            QuestSessionView(session: session)
        }
        .task(id: "\(app.userId)-\(app.revision)-\(questId)-\(calendar.freeNowMinutes.map(String.init) ?? "manual")") {
            await load()
        }
    }

    @ViewBuilder
    private func detail(_ quest: Quest) -> some View {
        Text(quest.title)
            .font(Theme.title(.largeTitle))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)

        rewardStrip(quest)
            .entrance()

        CategoryArt(category: quest.category)
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
            .accessibilityLabel(PersonalFormatting.category(quest.category))

        if let coordinate = quest.coordinate {
            Map(initialPosition: .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: coordinate.lat, longitude: coordinate.lng),
                span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
            ))) {
                Annotation(quest.place, coordinate: CLLocationCoordinate2D(latitude: coordinate.lat, longitude: coordinate.lng)) {
                    Circle()
                        .fill(Theme.plum)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Theme.lime, lineWidth: 3))
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityLabel("Map of \(quest.place)")
        }

        Text(quest.description)
            .font(Theme.body(.body))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)

        VStack(alignment: .leading, spacing: 12) {
            fact("Place", quest.place)
            Hairline()
            fact("Activity", PersonalFormatting.minutesLabel(quest.minutes))
            Hairline()
            fact("Time needed", PersonalFormatting.minutesLabel(quest.totalMinutes))
            if let distance = PersonalFormatting.distanceLabel(quest.distanceM) {
                Hairline()
                fact("Distance", distance)
            }
            Hairline()
            fact("Cost", PersonalFormatting.cost(quest.costCents))
            Hairline()
            fact("Party", PersonalFormatting.party(min: quest.minParty, max: quest.maxParty))
            Hairline()
            fact("Access", quest.stepFree ? "Step-free" : "Standard access")
        }
        .paperCard()

        VStack(alignment: .leading, spacing: 8) {
            Text("Why this fits")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
            Text(quest.reason)
                .font(Theme.body(.body))
                .foregroundStyle(Theme.plum)
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("Safety")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
            Text(quest.safety)
                .font(Theme.body(.body))
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }

        if let actionError {
            ErrorText(message: actionError)
        }

        blocked(quest)

        if typeSize.isAccessibilitySize && canAccept(quest) {
            terms
        }
    }

    private func rewardStrip(_ quest: Quest) -> some View {
        HStack(spacing: 24) {
            Label(PersonalFormatting.plusXP(quest.xp), systemImage: "bolt.fill")
                .foregroundStyle(Theme.plum)
            if let coins = quest.coins {
                CoinLabel(amount: coins, prefix: "+")
            }
        }
        .font(Theme.title(.title2))
        .paperCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reward: \(PersonalFormatting.xp(quest.xp))\(quest.coins.map { ", \($0) coins" } ?? "")")
    }

    private var terms: some View {
        Text("Accepting starts a two-hour window. You can leave it later. Completion is a self-confirm, not verified attendance.")
            .font(Theme.body(.footnote))
            .foregroundStyle(Theme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func canAccept(_ quest: Quest) -> Bool {
        active == nil && PersonalLogic.fits(quest, profile: app.profile, freeNowMinutes: calendar.freeNowMinutes)
    }

    /// Why this one can't be accepted, if it can't.
    @ViewBuilder
    private func blocked(_ quest: Quest) -> some View {
        if cheering {
            EmptyView()
        } else if let active, active.quest.id != quest.id {
            StatusPanel(
                title: "Another quest is already open",
                message: "Finish or leave \(active.quest.title) before accepting a new one.",
                retryTitle: "Open current quest",
                retry: { acceptedSession = active }
            )
        } else if active == nil && !PersonalLogic.fits(quest, profile: app.profile, freeNowMinutes: calendar.freeNowMinutes) {
            StatusPanel(
                title: "This no longer fits right now",
                message: "Detour rechecks the current window before starting. A later calendar gap is not available now.",
                retryTitle: calendar.freeNowMinutes == nil ? "Back" : "Use manual time",
                retry: {
                    if calendar.freeNowMinutes == nil {
                        dismiss()
                    } else {
                        calendar.disconnect()
                    }
                }
            )
        }
    }

    /// The main action, pinned above the tab bar.
    @ViewBuilder
    private var acceptBar: some View {
        if let quest, !unavailable || cheering {
            let open = active?.quest.id == quest.id
            if cheering || open || canAccept(quest) {
                VStack(spacing: 8) {
                    if cheering {
                        PokeableAlien(companion: app.companion, height: 110, cheering: true)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    } else if open, let active {
                        Button("Continue this quest") { acceptedSession = active }
                            .buttonStyle(PrimaryButtonStyle())
                    } else {
                        if !typeSize.isAccessibilitySize { terms }
                        LimeButton(title: "Accept quest", busy: accepting) {
                            Task { await accept(quest) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(wall)
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(Theme.body(.body).weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            quest = nil
            active = nil
            cheering = false
            loadedUserId = userId
        }
        unavailable = false
        do {
            async let questTask = PersonalAPI.quest(app.api, id: questId)
            async let todayTask = PersonalAPI.today(app.api)
            let nextQuest = try await questTask
            let today = try await todayTask
            guard userId == app.userId else { return }
            quest = nextQuest
            active = today.active
            loadError = nil
        } catch {
            guard userId == app.userId else { return }
            if PersonalFailure.isUnavailable(error) {
                unavailable = true
                loadError = PersonalFailure.message(for: error)
            } else {
                loadError = PersonalFailure.message(for: error)
            }
        }
    }

    private func accept(_ quest: Quest) async {
        guard PersonalLogic.fits(quest, profile: app.profile, freeNowMinutes: calendar.freeNowMinutes) else {
            actionError = "This quest no longer fits the current window."
            return
        }
        accepting = true
        actionError = nil
        defer { accepting = false }
        let userId = app.userId
        let key = PersonalAcceptKeys.shared.key(for: quest.id, userId: userId)
        do {
            let session = try await PersonalAPI.accept(app.api, questId: quest.id, key: key)
            guard userId == app.userId else { return }
            PersonalAcceptKeys.shared.clear(questId: quest.id)
            app.invalidate()
            Haptics.success()
            AccessibilityNotification.Announcement("Quest accepted").post()
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.4)) { cheering = true }
            try? await Task.sleep(for: .seconds(0.7))
            guard userId == app.userId else { return }
            active = session
            acceptedSession = session
            cheering = false
        } catch {
            guard userId == app.userId else { return }
            if PersonalFailure.isActiveSession(error) {
                await recoverActiveSession()
            } else if PersonalFailure.isUnavailable(error) {
                unavailable = true
                loadError = PersonalFailure.message(for: error)
            } else {
                actionError = PersonalFailure.message(for: error)
            }
        }
    }

    private func recoverActiveSession() async {
        do {
            let today = try await PersonalAPI.today(app.api)
            active = today.active
            if let session = today.active {
                acceptedSession = session
            } else {
                actionError = "A quest is already open, but it could not be loaded. Refresh Today."
            }
        } catch {
            actionError = PersonalFailure.message(for: error)
        }
    }
}
