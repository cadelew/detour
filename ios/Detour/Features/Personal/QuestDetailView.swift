import MapKit
import SwiftUI

struct QuestDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(CalendarAvailability.self) private var calendar
    @Environment(\.dismiss) private var dismiss

    var questId: String

    @State private var quest: Quest?
    @State private var active: QuestSession?
    @State private var loadError: String?
    @State private var unavailable = false
    @State private var isLoading = false
    @State private var accepting = false
    @State private var actionError: String?
    @State private var acceptedSession: QuestSession?
    @State private var loadedUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if isLoading && quest == nil {
                    LoadingPanel(label: "Opening this quest")
                } else if unavailable {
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
        DetourWordmark()

        JournalMasthead(
            kicker: PersonalFormatting.category(quest.category),
            title: quest.title,
            subtitle: quest.place
        )

        QuestPhotoHero(quest: quest, height: 240)

        if let coordinate = quest.coordinate {
            Map(initialPosition: .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: coordinate.lat, longitude: coordinate.lng),
                span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
            ))) {
                Annotation(quest.place, coordinate: CLLocationCoordinate2D(latitude: coordinate.lat, longitude: coordinate.lng)) {
                    Circle()
                        .fill(Theme.forest)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().stroke(Theme.lime, lineWidth: 3))
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityLabel("Map of \(quest.place)")
        }

        Text(quest.description)
            .font(.body)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)

        VStack(alignment: .leading, spacing: 12) {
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
            Hairline()
            fact("Reward", PersonalFormatting.xp(quest.xp))
        }
        .padding(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.forest.opacity(0.16), lineWidth: 1)
        )

        VStack(alignment: .leading, spacing: 8) {
            Text("Why this fits")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)
            Text(quest.reason)
                .font(.body)
                .foregroundStyle(Theme.forest)
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("Safety")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)
            Text(quest.safety)
                .font(.body)
                .foregroundStyle(Theme.ink.opacity(0.84))
                .fixedSize(horizontal: false, vertical: true)
        }

        if let actionError {
            ErrorText(message: actionError)
        }

        actions(for: quest)
    }

    @ViewBuilder
    private func actions(for quest: Quest) -> some View {
        if let active, active.quest.id == quest.id {
            NavigationLink(value: PersonalRoute.session(active)) {
                Text("Continue this quest")
                    .font(.headline)
                    .foregroundStyle(Theme.forest)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.lime)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        } else if let active {
            StatusPanel(
                title: "Another quest is already open",
                message: "Finish or leave \(active.quest.title) before accepting a new one.",
                retryTitle: "Open current quest",
                retry: { acceptedSession = active }
            )
        } else if !PersonalLogic.fits(quest, profile: app.profile, freeNowMinutes: calendar.freeNowMinutes) {
            StatusPanel(
                title: calendar.freeNowMinutes == 0 ? "This does not fit a busy moment" : "This no longer fits right now",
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
        } else {
            LimeButton(title: "Accept quest", busy: accepting) {
                Task { await accept(quest) }
            }
            Text("Accepting starts a two-hour window. You can leave it later. Completion is a self-confirm, not verified attendance.")
                .font(.footnote)
                .foregroundStyle(Theme.ink.opacity(0.72))
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.ink.opacity(0.7))
            Spacer()
            Text(value)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            quest = nil
            active = nil
            loadedUserId = userId
        }
        isLoading = true
        unavailable = false
        defer { isLoading = false }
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
            acceptedSession = session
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
