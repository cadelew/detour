import XCTest
@testable import Detour

@MainActor
final class CalendarAvailabilityTests: XCTestCase {
    func testInitStartsInManualMode() {
        let calendar = CalendarAvailability(source: FakeCalendarSource())
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertNil(calendar.nextFree)
        XCTAssertEqual(calendar.connectionState, .manual)
        XCTAssertFalse(calendar.isConnected)
    }

    func testRefreshNeverPromptsAndLeavesManualStateAlone() async {
        let source = FakeCalendarSource()
        source.status = .notDetermined
        let calendar = CalendarAvailability(source: source)
        await calendar.refresh()
        XCTAssertEqual(source.requestCount, 0)
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertEqual(calendar.connectionState, .manual)
    }

    func testConnectWithExistingFullAccessDoesNotPromptAgain() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        source.events = [busyNowEvent()]
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })
        await calendar.connect()
        XCTAssertEqual(source.requestCount, 0)
        XCTAssertEqual(calendar.freeNowMinutes, 0)
        XCTAssertTrue(calendar.isConnected)
    }

    func testConnectRequestsFullAccessOnlyWhenNeeded() async {
        let source = FakeCalendarSource()
        source.status = .notDetermined
        source.grantOnRequest = .fullAccess
        source.events = []
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })
        XCTAssertTrue(calendar.needsPermissionExplanation)
        await calendar.connect()
        XCTAssertEqual(source.requestCount, 1)
        XCTAssertEqual(calendar.freeNowMinutes, 24 * 60)
        XCTAssertTrue(calendar.isConnected)
        XCTAssertFalse(calendar.needsPermissionExplanation)
    }

    func testWriteOnlyAccessStaysManualUntilFullAccess() async {
        let source = FakeCalendarSource()
        source.status = .writeOnly
        source.grantOnRequest = .writeOnly
        let calendar = CalendarAvailability(source: source)
        XCTAssertTrue(calendar.needsPermissionExplanation)
        await calendar.connect()
        XCTAssertEqual(source.requestCount, 1)
        XCTAssertEqual(calendar.connectionState, .needsFullAccess)
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertFalse(calendar.isConnected)
    }

    func testDeniedConnectStaysManualWithoutDerivedTime() async {
        let source = FakeCalendarSource()
        source.status = .notDetermined
        source.grantOnRequest = .denied
        let calendar = CalendarAvailability(source: source)
        await calendar.connect()
        XCTAssertEqual(calendar.connectionState, .denied)
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertNil(calendar.nextFree)
        XCTAssertFalse(calendar.isConnected)
    }

    func testBusyNowAndNextFreeFollowContract() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        let now = fixedNow
        source.events = [
            CalendarEventSnapshot(
                start: now.addingTimeInterval(-15 * 60),
                end: now.addingTimeInterval(45 * 60),
                isAllDay: false,
                availability: .busy,
                status: .confirmed,
                userDeclined: false
            ),
            CalendarEventSnapshot(
                start: now.addingTimeInterval(90 * 60),
                end: now.addingTimeInterval(120 * 60),
                isAllDay: false,
                availability: .busy,
                status: .confirmed,
                userDeclined: false
            )
        ]
        let calendar = CalendarAvailability(source: source, clock: { now })
        await calendar.connect()
        XCTAssertEqual(calendar.freeNowMinutes, 0)
        XCTAssertEqual(calendar.nextFree?.start, now.addingTimeInterval(45 * 60))
        XCTAssertEqual(calendar.nextFree?.end, now.addingTimeInterval(90 * 60))
    }

    func testDisconnectClearsDerivedStateAndIgnoresLaterRefresh() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        source.events = [busyNowEvent()]
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })
        await calendar.connect()
        XCTAssertEqual(calendar.freeNowMinutes, 0)

        calendar.disconnect()
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertNil(calendar.nextFree)
        XCTAssertEqual(calendar.connectionState, .manual)
        XCTAssertEqual(source.stopCount, 1)

        source.events = []
        await calendar.refresh()
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertEqual(source.fetchCount, 1)
    }

    func testRevocationOnRefreshClearsDerivedState() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        source.events = [busyNowEvent()]
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })
        await calendar.connect()
        XCTAssertEqual(calendar.freeNowMinutes, 0)

        source.status = .denied
        await calendar.refresh()
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertNil(calendar.nextFree)
        XCTAssertEqual(calendar.connectionState, .denied)
        XCTAssertFalse(calendar.isConnected)
    }

    func testStoreChangeRefreshPicksUpNewBusyEvent() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        source.events = []
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })
        await calendar.connect()
        XCTAssertEqual(calendar.freeNowMinutes, 24 * 60)

        source.events = [busyNowEvent()]
        source.emitChange()
        await waitUntil { calendar.freeNowMinutes == 0 }
        XCTAssertEqual(calendar.freeNowMinutes, 0)
    }

    func testFetchErrorClearsDerivedStateAndPendingWork() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        source.events = [busyNowEvent()]
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })
        await calendar.connect()
        XCTAssertEqual(calendar.freeNowMinutes, 0)

        source.fetchError = FakeCalendarError.boom
        await calendar.refresh()
        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertNil(calendar.nextFree)
        XCTAssertEqual(calendar.connectionState, .failed)
        XCTAssertEqual(source.stopCount, 1)
    }

    func testStaleRefreshAfterDisconnectDoesNotRestoreBusyState() async {
        let source = FakeCalendarSource()
        source.status = .fullAccess
        source.events = [busyNowEvent()]
        source.holdFetches = true
        let calendar = CalendarAvailability(source: source, clock: { self.fixedNow })

        let connecting = Task { await calendar.connect() }
        await waitUntil { source.pendingFetch != nil }
        calendar.disconnect()
        source.releaseFetch()
        await connecting.value

        XCTAssertNil(calendar.freeNowMinutes)
        XCTAssertNil(calendar.nextFree)
        XCTAssertFalse(calendar.isConnected)
    }

    private var fixedNow: Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: "2027-01-15T18:00:00.000Z")!
    }

    private func busyNowEvent() -> CalendarEventSnapshot {
        CalendarEventSnapshot(
            start: fixedNow.addingTimeInterval(-10 * 60),
            end: fixedNow.addingTimeInterval(50 * 60),
            isAllDay: false,
            availability: .busy,
            status: .confirmed,
            userDeclined: false
        )
    }

    private func waitUntil(_ predicate: @escaping () -> Bool) async {
        for _ in 0..<50 {
            if predicate() { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

private enum FakeCalendarError: Error {
    case boom
}

@MainActor
private final class FakeCalendarSource: CalendarEventSourcing {
    var status: CalendarAuthStatus = .notDetermined
    var grantOnRequest: CalendarAuthStatus = .denied
    var events: [CalendarEventSnapshot] = []
    var fetchError: Error?
    var holdFetches = false
    var requestCount = 0
    var fetchCount = 0
    var stopCount = 0
    var pendingFetch: CheckedContinuation<Void, Never>?
    private var changeHandler: (@MainActor () -> Void)?

    func authorizationStatus() -> CalendarAuthStatus { status }

    func requestFullAccess() async throws -> Bool {
        requestCount += 1
        status = grantOnRequest
        return status == .fullAccess
    }

    func fetchEvents(from start: Date, to end: Date) async throws -> [CalendarEventSnapshot] {
        fetchCount += 1
        if holdFetches {
            await withCheckedContinuation { continuation in
                pendingFetch = continuation
            }
        }
        if let fetchError { throw fetchError }
        return events.filter { $0.end > start && $0.start < end }
    }

    func startObservingChanges(_ handler: @escaping @MainActor () -> Void) {
        changeHandler = handler
    }

    func stopObservingChanges() {
        stopCount += 1
        changeHandler = nil
    }

    func emitChange() {
        changeHandler?()
    }

    func releaseFetch() {
        pendingFetch?.resume()
        pendingFetch = nil
        holdFetches = false
    }
}
