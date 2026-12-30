import XCTest
@testable import Detour

@MainActor
final class ExplorePrivacyTests: XCTestCase {
    func testDisclosuresStayHonestAndLocal() {
        XCTAssertTrue(ExplorePrivacy.appleMapsDisclosure.contains("Apple Maps"))
        XCTAssertTrue(ExplorePrivacy.appleMapsDisclosure.contains("never receives your coordinates"))
        XCTAssertTrue(ExplorePrivacy.locationDisclosure.contains("never start GPS"))
        XCTAssertTrue(ExplorePrivacy.memoryOnlyDisclosure.contains("stay in memory"))
        XCTAssertEqual(
            ExplorePrivacy.straightLineLabel(meters: 800),
            "\(PersonalFormatting.distance(800)) straight-line"
        )
        XCTAssertTrue(ExplorePrivacy.straightLineLabel(meters: 800).contains("straight-line"))
        XCTAssertTrue(ExplorePrivacy.fitCopy(.unverified).contains("unverified"))
        XCTAssertTrue(ExplorePrivacy.fitCopy(.suppressedForStepFree).contains("Step-free"))
    }

    func testSessionDoesNotPersistOriginOrQuery() async {
        let defaults = UserDefaults.standard
        let before = Set(defaults.dictionaryRepresentation().keys)
        let session = ExploreSession(locator: PrivacyLocator(), searcher: PrivacySearcher())
        session.bind(userId: "privacy-user")
        await session.search(
            query: "Reykjavik",
            quests: [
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
            ],
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )
        session.reset()

        let after = Set(defaults.dictionaryRepresentation().keys)
        let added = after.subtracting(before)
        XCTAssertTrue(added.filter { $0.localizedCaseInsensitiveContains("explore") || $0.localizedCaseInsensitiveContains("location") }.isEmpty)
        XCTAssertNil(defaults.object(forKey: "explore.origin"))
        XCTAssertNil(defaults.object(forKey: "explore.query"))
        XCTAssertNil(session.origin)
        XCTAssertEqual(session.lastQuery, "")
    }

    func testPortableQuestSnapshotOmitsCoordinates() {
        let quest = Quest(
            id: "10000000-0000-4000-8000-000000000099",
            title: "Photograph three shapes from one spot",
            description: "Look around and notice shapes.",
            category: "outdoors",
            place: "Anywhere",
            lat: nil,
            lng: nil,
            minutes: 15,
            totalMinutes: 15,
            distanceM: nil,
            costCents: 0,
            minParty: 1,
            maxParty: 1,
            stepFree: true,
            safety: "Stay aware of your surroundings.",
            xp: 40,
            reason: "Fits a short window"
        )
        XCTAssertTrue(quest.isPortable)
        let snapshot = quest.exploreSnapshot
        XCTAssertEqual(snapshot.id, quest.id)
        XCTAssertEqual(snapshot.title, quest.title)
        XCTAssertNil(quest.lat)
        XCTAssertNil(quest.lng)
        XCTAssertNil(quest.distanceM)
    }
}

@MainActor
private final class PrivacyLocator: ExploreLocating {
    var authorization: ExploreAuthorization = .notDetermined
    var isApproximate = false
    var servicesEnabled = true

    func requestWhenInUse() async -> ExploreAuthorization { .denied }

    func requestOneFix() async throws -> ExploreFix {
        throw ExploreLocationError.denied
    }
}

@MainActor
private final class PrivacySearcher: ExploreSearching {
    func searchOrigin(query: String) async throws -> ExploreSearchHit? {
        ExploreSearchHit(name: query, point: ExplorePoint(lat: 64.1466, lng: -21.9426))
    }

    func nearbyPlaces(
        origin: ExplorePoint,
        radiusM: Int,
        kinds: Set<ExploreMatching.PlaceKind>
    ) async throws -> [ExplorePlace] {
        [
            ExplorePlace(id: "park", name: "City Park", kind: .park, point: origin)
        ]
    }

    func walkingMinutes(from: ExplorePoint, to: ExplorePoint) async throws -> (outbound: Int, inbound: Int)? {
        (2, 2)
    }
}
