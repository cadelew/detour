import EventKit
import Foundation

enum CalendarAuthStatus: Equatable, Sendable {
    case notDetermined
    case restricted
    case denied
    case writeOnly
    case fullAccess
}

@MainActor
protocol CalendarEventSourcing: AnyObject {
    func authorizationStatus() -> CalendarAuthStatus
    func requestFullAccess() async throws -> Bool
    func fetchEvents(from start: Date, to end: Date) async throws -> [CalendarEventSnapshot]
    func startObservingChanges(_ handler: @escaping @MainActor () -> Void)
    func stopObservingChanges()
}

@MainActor
final class EventKitCalendarSource: CalendarEventSourcing {
    private let store = EKEventStore()
    private var observer: NSObjectProtocol?

    func authorizationStatus() -> CalendarAuthStatus {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined:
            return .notDetermined
        case .restricted:
            return .restricted
        case .denied:
            return .denied
        case .writeOnly:
            return .writeOnly
        case .fullAccess:
            return .fullAccess
        case .authorized:
            return .fullAccess
        @unknown default:
            return .denied
        }
    }

    func requestFullAccess() async throws -> Bool {
        try await store.requestFullAccessToEvents()
    }

    func fetchEvents(from start: Date, to end: Date) async throws -> [CalendarEventSnapshot] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap(Self.snapshot(from:))
    }

    func startObservingChanges(_ handler: @escaping @MainActor () -> Void) {
        stopObservingChanges()
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { _ in
            Task { @MainActor in
                handler()
            }
        }
    }

    func stopObservingChanges() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    private static func snapshot(from event: EKEvent) -> CalendarEventSnapshot? {
        guard let start = event.startDate, let end = event.endDate else { return nil }
        return CalendarEventSnapshot(
            start: start,
            end: end,
            isAllDay: event.isAllDay,
            availability: availability(from: event.availability),
            status: status(from: event.status),
            userDeclined: userDeclined(event)
        )
    }

    private static func availability(from value: EKEventAvailability) -> CalendarEventAvailability {
        switch value {
        case .busy: return .busy
        case .tentative: return .tentative
        case .free: return .free
        case .unavailable: return .unavailable
        case .notSupported: return .unknown
        @unknown default: return .unknown
        }
    }

    private static func status(from value: EKEventStatus) -> CalendarEventStatus {
        switch value {
        case .none: return .none
        case .confirmed: return .confirmed
        case .tentative: return .tentative
        case .canceled: return .canceled
        @unknown default: return .none
        }
    }

    private static func userDeclined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { attendee in
            attendee.isCurrentUser && attendee.participantStatus == .declined
        } ?? false
    }
}
