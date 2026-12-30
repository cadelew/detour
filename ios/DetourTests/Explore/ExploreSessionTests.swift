import XCTest
@testable import Detour

@MainActor
final class ExploreSessionTests: XCTestCase {
    func testManualPinDoesNotRequestLocation() async {
        let locator = FakeLocator()
        let searcher = FakeSearcher()
        let session = ExploreSession(locator: locator, searcher: searcher)
        session.bind(userId: "user-a")

        await session.dropPin(
            ExplorePoint(lat: 48.8566, lng: 2.3522),
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )

        XCTAssertEqual(locator.whenInUseRequests, 0)
        XCTAssertEqual(locator.fixRequests, 0)
        XCTAssertFalse(session.requestedLocation)
        XCTAssertEqual(session.origin?.source, .pin)
        XCTAssertEqual(session.matches.first?.place.name, "Canal Park")
    }

    func testSearchSetsOriginWithoutGPS() async {
        let locator = FakeLocator()
        let searcher = FakeSearcher()
        searcher.originHit = ExploreSearchHit(name: "Lisbon", point: ExplorePoint(lat: 38.7223, lng: -9.1393))
        let session = ExploreSession(locator: locator, searcher: searcher)

        await session.search(
            query: "Lisbon",
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )

        XCTAssertEqual(locator.whenInUseRequests, 0)
        XCTAssertEqual(session.origin?.label, "Lisbon")
        XCTAssertEqual(session.origin?.source, .search)
        XCTAssertEqual(session.lastQuery, "Lisbon")
    }

    func testDeniedLocationKeepsManualMode() async {
        let locator = FakeLocator()
        locator.authorization = .denied
        let session = ExploreSession(locator: locator, searcher: FakeSearcher())

        await session.useMyLocation(
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )

        XCTAssertEqual(session.locationStatus, .denied)
        XCTAssertNil(session.origin)
        XCTAssertEqual(locator.fixRequests, 0)
        XCTAssertTrue(session.searchMessage?.contains("Search anywhere") == true)
    }

    func testUnavailableServicesDoNotInventAFix() async {
        let locator = FakeLocator()
        locator.servicesEnabled = false
        let session = ExploreSession(locator: locator, searcher: FakeSearcher())

        await session.useMyLocation(
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )

        XCTAssertEqual(session.locationStatus, .unavailable)
        XCTAssertNil(session.origin)
        XCTAssertEqual(locator.whenInUseRequests, 0)
    }

    func testApproximateFixIsLabeledAndOneShot() async {
        let locator = FakeLocator()
        locator.authorization = .authorized
        locator.fix = ExploreFix(
            point: ExplorePoint(lat: 40.7128, lng: -74.0060),
            approximate: true,
            horizontalAccuracy: 1500
        )
        let session = ExploreSession(locator: locator, searcher: FakeSearcher())

        await session.useMyLocation(
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )

        XCTAssertEqual(locator.fixRequests, 1)
        XCTAssertEqual(session.origin?.approximate, true)
        XCTAssertEqual(session.locationStatus, .ready(approximate: true))
        XCTAssertEqual(session.origin?.source, .location)
    }

    func testResetClearsMemoryAndIgnoresStaleResults() async {
        let searcher = FakeSearcher()
        searcher.delayNanoseconds = 80_000_000
        searcher.originHit = ExploreSearchHit(name: "Oslo", point: ExplorePoint(lat: 59.9139, lng: 10.7522))
        let session = ExploreSession(locator: FakeLocator(), searcher: searcher)

        async let pending: Void = session.search(
            query: "Oslo",
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )
        try? await Task.sleep(nanoseconds: 20_000_000)
        session.reset()
        await pending

        XCTAssertNil(session.origin)
        XCTAssertTrue(session.places.isEmpty)
        XCTAssertTrue(session.matches.isEmpty)
        XCTAssertEqual(session.lastQuery, "")
        XCTAssertFalse(session.requestedLocation)
    }

    func testAccountChangeClearsPreviousPlace() async {
        let session = ExploreSession(locator: FakeLocator(), searcher: FakeSearcher())
        session.bind(userId: "user-a")
        await session.dropPin(
            ExplorePoint(lat: 35.6762, lng: 139.6503),
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )
        XCTAssertNotNil(session.origin)

        session.bind(userId: "user-b")
        XCTAssertEqual(session.userId, "user-b")
        XCTAssertNil(session.origin)
        XCTAssertTrue(session.matches.isEmpty)
    }

    func testStaleCallbackAfterManualPinIsIgnored() {
        let session = ExploreSession(locator: FakeLocator(), searcher: FakeSearcher())
        let stale = session.currentGeneration()
        session.reset()
        session.applySearchResultsForTesting(
            token: stale,
            origin: ExploreOrigin(
                source: .location,
                point: ExplorePoint(lat: 1, lng: 1),
                label: "Stale",
                approximate: false
            ),
            places: [
                ExplorePlace(
                    id: "stale",
                    name: "Stale Park",
                    kind: .park,
                    point: ExplorePoint(lat: 1, lng: 1)
                )
            ],
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )
        XCTAssertNil(session.origin)
        XCTAssertTrue(session.matches.isEmpty)
    }

    func testOfflineSearchKeepsPortableFallbackMessage() async {
        let searcher = FakeSearcher()
        searcher.failNearby = true
        searcher.originHit = ExploreSearchHit(name: "Kyoto", point: ExplorePoint(lat: 35.0116, lng: 135.7681))
        let session = ExploreSession(locator: FakeLocator(), searcher: searcher)

        await session.search(
            query: "Kyoto",
            quests: [outdoorQuest()],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )

        XCTAssertEqual(session.origin?.label, "Kyoto")
        XCTAssertTrue(session.matches.isEmpty)
        XCTAssertTrue(session.searchMessage?.contains("Self-guided quests") == true)
    }

    private func outdoorQuest() -> ExploreQuestSnapshot {
        ExploreQuestSnapshot(
            id: "portable-out",
            title: "Watch the trees for five minutes",
            description: "Stand in a park and observe.",
            category: "outdoors",
            minutes: 15,
            totalMinutes: 15,
            xp: 40,
            stepFree: false
        )
    }
}

@MainActor
private final class FakeLocator: ExploreLocating {
    var authorization: ExploreAuthorization = .notDetermined
    var isApproximate = false
    var servicesEnabled = true
    var whenInUseRequests = 0
    var fixRequests = 0
    var fix = ExploreFix(
        point: ExplorePoint(lat: 0, lng: 0),
        approximate: false,
        horizontalAccuracy: 20
    )

    func requestWhenInUse() async -> ExploreAuthorization {
        whenInUseRequests += 1
        if authorization == .notDetermined {
            authorization = .authorized
        }
        return authorization
    }

    func requestOneFix() async throws -> ExploreFix {
        fixRequests += 1
        return fix
    }
}

@MainActor
private final class FakeSearcher: ExploreSearching {
    var originHit: ExploreSearchHit?
    var failNearby = false
    var delayNanoseconds: UInt64 = 0
    var nearby: [ExplorePlace] = [
        ExplorePlace(
            id: "canal-park",
            name: "Canal Park",
            kind: .park,
            point: ExplorePoint(lat: 48.8566, lng: 2.3522)
        )
    ]

    func searchOrigin(query: String) async throws -> ExploreSearchHit? {
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return originHit ?? ExploreSearchHit(name: query, point: ExplorePoint(lat: 48.8566, lng: 2.3522))
    }

    func nearbyPlaces(
        origin: ExplorePoint,
        radiusM: Int,
        kinds: Set<ExploreMatching.PlaceKind>
    ) async throws -> [ExplorePlace] {
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        if failNearby {
            throw ExploreSearchError.failed
        }
        return nearby.filter { kinds.contains($0.kind) }.map { place in
            var copy = place
            copy.point = origin
            return copy
        }
    }

    func walkingMinutes(from: ExplorePoint, to: ExplorePoint) async throws -> (outbound: Int, inbound: Int)? {
        (3, 3)
    }
}
