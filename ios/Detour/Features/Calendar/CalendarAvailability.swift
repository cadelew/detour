import Foundation
import Observation
import UIKit

enum CalendarConnectionState: Equatable, Sendable {
    case manual
    case connecting
    case connected
    case denied
    case restricted
    case needsFullAccess
    case failed
}

@MainActor
@Observable
final class CalendarAvailability {
    /// `nil` means manual mode. `0` means busy now. Otherwise whole free minutes.
    var freeNowMinutes: Int?
    var nextFree: DateInterval?

    private(set) var connectionState: CalendarConnectionState = .manual
    private(set) var statusMessage: String?
    private(set) var isRefreshing = false
    private(set) var lastRefreshedAt: Date?

    var isConnected: Bool { connectionState == .connected }
    var needsPermissionExplanation: Bool {
        switch source.authorizationStatus() {
        case .notDetermined, .writeOnly:
            return true
        case .fullAccess, .denied, .restricted:
            return false
        }
    }

    private let source: any CalendarEventSourcing
    private let clock: () -> Date
    private let startsLifecycleObservers: Bool

    private var optedIn = false
    private var generation = 0
    private var permissionRequestInFlight = false
    private var minuteTask: Task<Void, Never>?
    private var foregroundObserver: NSObjectProtocol?

    init() {
        self.source = EventKitCalendarSource()
        self.clock = { Date() }
        self.startsLifecycleObservers = true
    }

    init(
        source: any CalendarEventSourcing,
        clock: @escaping () -> Date = { Date() },
        startsLifecycleObservers: Bool = false
    ) {
        self.source = source
        self.clock = clock
        self.startsLifecycleObservers = startsLifecycleObservers
    }

    func connect() async {
        if permissionRequestInFlight { return }
        statusMessage = nil

        let status = source.authorizationStatus()
        switch status {
        case .restricted:
            applyInactive(state: .restricted, message: Self.restrictedCopy)
            return
        case .denied:
            applyInactive(state: .denied, message: Self.deniedCopy)
            return
        case .fullAccess:
            beginConnectedSession()
            await refresh()
            return
        case .notDetermined, .writeOnly:
            break
        }

        permissionRequestInFlight = true
        connectionState = .connecting
        defer { permissionRequestInFlight = false }

        do {
            let granted = try await source.requestFullAccess()
            let updated = source.authorizationStatus()
            if granted, updated == .fullAccess {
                beginConnectedSession()
                await refresh()
            } else if updated == .writeOnly {
                applyInactive(state: .needsFullAccess, message: Self.writeOnlyCopy)
            } else if updated == .restricted {
                applyInactive(state: .restricted, message: Self.restrictedCopy)
            } else {
                applyInactive(state: .denied, message: Self.deniedCopy)
            }
        } catch {
            applyInactive(
                state: .failed,
                message: "Calendar access could not be requested. \(error.localizedDescription)"
            )
        }
    }

    /// Recomputes free time from the on-device calendar. Never shows a permission prompt.
    func refresh() async {
        guard optedIn else { return }
        let token = generation

        let status = source.authorizationStatus()
        guard status == .fullAccess else {
            handleRevocation(status)
            return
        }

        isRefreshing = true
        let now = clock()
        let window = CalendarGapLogic.window(from: now)
        do {
            let events = try await source.fetchEvents(from: window.start, to: window.end)
            guard !Task.isCancelled, token == generation, optedIn else {
                if token == generation { isRefreshing = false }
                return
            }
            let result = CalendarGapLogic.availability(now: now, events: events, windowEnd: window.end)
            freeNowMinutes = result.freeNowMinutes
            nextFree = result.nextFree
            connectionState = .connected
            statusMessage = nil
            lastRefreshedAt = now
            isRefreshing = false
        } catch {
            guard token == generation else { return }
            clearDerivedState()
            stopSessionWork()
            optedIn = false
            connectionState = .failed
            statusMessage = "Couldn't read calendar free time. Detour is back in manual mode. \(error.localizedDescription)"
            isRefreshing = false
        }
    }

    /// Busy spans for the crew time grid, asking for access if needed. Nil when access is refused.
    func busySpans(in window: DateInterval) async -> [DateInterval]? {
        switch source.authorizationStatus() {
        case .notDetermined, .writeOnly:
            guard (try? await source.requestFullAccess()) == true else { return nil }
        case .denied, .restricted:
            return nil
        case .fullAccess:
            break
        }
        guard source.authorizationStatus() == .fullAccess,
              let events = try? await source.fetchEvents(from: window.start, to: window.end)
        else { return nil }
        return CalendarGapLogic.busySpans(from: events, window: window)
    }

    func disconnect() {
        generation += 1
        optedIn = false
        permissionRequestInFlight = false
        clearDerivedState()
        stopSessionWork()
        connectionState = .manual
        statusMessage = Self.disconnectedCopy
        isRefreshing = false
        lastRefreshedAt = nil
    }

    private func beginConnectedSession() {
        optedIn = true
        generation += 1
        connectionState = .connected
        source.startObservingChanges { [weak self] in
            Task { @MainActor in
                await self?.refresh()
            }
        }
        startMinuteTicks()
        startForegroundObserverIfNeeded()
    }

    private func handleRevocation(_ status: CalendarAuthStatus) {
        generation += 1
        optedIn = false
        clearDerivedState()
        stopSessionWork()
        isRefreshing = false
        lastRefreshedAt = nil
        switch status {
        case .restricted:
            connectionState = .restricted
            statusMessage = Self.restrictedCopy
        case .writeOnly:
            connectionState = .needsFullAccess
            statusMessage = Self.writeOnlyCopy
        case .notDetermined:
            connectionState = .manual
            statusMessage = "Calendar access is no longer available. Detour is back in manual mode."
        case .denied, .fullAccess:
            connectionState = .denied
            statusMessage = Self.deniedCopy
        }
    }

    private func applyInactive(state: CalendarConnectionState, message: String) {
        generation += 1
        optedIn = false
        clearDerivedState()
        stopSessionWork()
        connectionState = state
        statusMessage = message
        isRefreshing = false
        lastRefreshedAt = nil
    }

    private func clearDerivedState() {
        freeNowMinutes = nil
        nextFree = nil
    }

    private func stopSessionWork() {
        minuteTask?.cancel()
        minuteTask = nil
        source.stopObservingChanges()
        if let foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
            self.foregroundObserver = nil
        }
    }

    private func startMinuteTicks() {
        minuteTask?.cancel()
        minuteTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { break }
                await self?.refresh()
            }
        }
    }

    private func startForegroundObserverIfNeeded() {
        guard startsLifecycleObservers else { return }
        guard foregroundObserver == nil else { return }
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.refresh()
            }
        }
    }

    static let explanationTitle = "Read free time on this iPhone"
    static let explanationBody = """
    Detour can look at calendars already on this iPhone, including Google calendars synced into iOS. It reads event times only, never writes, and never sends calendars, event details, or busy ranges to Detour or a crew.

    iOS 17 asks for full calendar access before an app can read events. Detour still uses that access as read-only. You can disconnect here without changing the iOS permission. To revoke access completely, use iOS Settings.
    """
    static let deniedCopy = "Calendar access is off in iOS Settings. Detour stays in manual mode until you allow full access there. Disconnecting in Detour does not change the iOS permission."
    static let restrictedCopy = "Calendar access is restricted on this iPhone. Detour stays in manual mode."
    static let writeOnlyCopy = "iOS granted write-only calendar access, which cannot read free time. Allow full access to use calendar sync. Detour still never writes events."
    static let disconnectedCopy = "Calendar sync is off. iOS may still list calendar permission until you change it in Settings."
}
