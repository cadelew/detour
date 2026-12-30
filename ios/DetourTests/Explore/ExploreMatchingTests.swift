import XCTest
@testable import Detour

final class ExploreMatchingTests: XCTestCase {
    private let origin = ExplorePoint(lat: 38.7223, lng: -9.1393)

    func testOutdoorObservationMatchesParkAndRejectsCafe() {
        let quest = snapshot(
            id: "q-out",
            title: "Photograph three shapes from one spot",
            description: "Look around a park and notice shapes.",
            category: "outdoors",
            minutes: 15
        )
        XCTAssertTrue(ExploreMatching.kinds(for: quest).contains(.park))
        XCTAssertFalse(ExploreMatching.kinds(for: quest).contains(.cafe))

        let park = place(id: "p1", name: "Jardim da Estrela", kind: .park, lat: 38.7223, lng: -9.1393)
        let cafe = place(id: "c1", name: "Neighborhood Cafe", kind: .cafe, lat: 38.7224, lng: -9.1394)
        XCTAssertTrue(ExploreMatching.isCompatible(place: park, quest: quest))
        XCTAssertFalse(ExploreMatching.isCompatible(place: cafe, quest: quest))
    }

    func testHomeBoundFoodQuestDoesNotMatchVenues() {
        let quest = snapshot(
            id: "q-food",
            title: "Taste-test two foods already on hand",
            description: "Use foods you already have at home.",
            category: "food",
            minutes: 15
        )
        XCTAssertTrue(ExploreMatching.kinds(for: quest).isEmpty)
        let cafe = place(id: "c1", name: "Corner Cafe", kind: .cafe, lat: 38.7223, lng: -9.1393)
        XCTAssertFalse(ExploreMatching.isCompatible(place: cafe, quest: quest))
    }

    func testCafeQuestMatchesCafeOnlyWhenCopyImpliesAVisit() {
        let quest = snapshot(
            id: "q-cafe",
            title: "Find a new coffee spot",
            description: "Visit a cafe and try a drink you have not ordered before.",
            category: "food",
            minutes: 20
        )
        XCTAssertEqual(ExploreMatching.kinds(for: quest), [.cafe])
    }

    func testUnverifiedPOITypeAndEmptyNameAreRejected() {
        XCTAssertNil(ExploreMatching.PlaceKind.from(poi: nil))
        XCTAssertEqual(ExploreMatching.PlaceKind.from(poi: .park), .park)

        let unnamed = ExplorePlace(
            id: "blank",
            name: "   ",
            kind: .park,
            point: origin
        )
        let verified = ExploreMatching.verifiedPlaces([unnamed], origin: origin, radiusM: 2000)
        XCTAssertTrue(verified.isEmpty)
    }

    func testRadiusBoundaryKeepsExactEdgeAndDropsFartherPlaces() {
        let near = place(id: "near", name: "Near Park", kind: .park, lat: origin.lat, lng: origin.lng)
        let radius = 500
        let edge = point(atMeters: Double(radius) - 1, from: origin)
        let beyond = point(atMeters: Double(radius) + 25, from: origin)
        let edgePlace = ExplorePlace(id: "edge", name: "Edge Park", kind: .park, point: edge)
        let farPlace = ExplorePlace(id: "far", name: "Far Park", kind: .park, point: beyond)

        XCTAssertLessThanOrEqual(ExploreMatching.haversineMeters(from: origin, to: edge), Double(radius))
        XCTAssertGreaterThan(ExploreMatching.haversineMeters(from: origin, to: beyond), Double(radius))
        let kept = ExploreMatching.verifiedPlaces([near, edgePlace, farPlace], origin: origin, radiusM: radius)
        XCTAssertEqual(Set(kept.map(\.id)), ["near", "edge"])
    }

    func testNeverAssignsRandomPinsWhenNoQuestIsCompatible() {
        let food = snapshot(
            id: "q-food",
            title: "Taste-test two foods already on hand",
            description: "Stay where you are sitting.",
            category: "food",
            minutes: 15
        )
        let park = place(id: "p1", name: "City Park", kind: .park, lat: 38.7223, lng: -9.1393)
        let matches = ExploreMatching.match(
            places: [park],
            quests: [food],
            origin: origin,
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false
        )
        XCTAssertTrue(matches.isEmpty)
    }

    func testWalkingMinutesRoundUpAndExactWindowFits() {
        XCTAssertEqual(ExploreMatching.walkingMinutes(distanceM: 70), 1)
        XCTAssertEqual(ExploreMatching.walkingMinutes(distanceM: 71), 2)
        XCTAssertEqual(ExploreMatching.walkingMinutes(travelTime: 60), 1)
        XCTAssertEqual(ExploreMatching.walkingMinutes(travelTime: 61), 2)

        let exact = ExploreMatching.evaluateFit(
            activityMinutes: 15,
            outboundMinutes: 5,
            returnMinutes: 5,
            windowMinutes: 30,
            stepFree: false
        )
        XCTAssertEqual(exact, .fits(totalMinutes: 30))

        let over = ExploreMatching.evaluateFit(
            activityMinutes: 15,
            outboundMinutes: 5,
            returnMinutes: 5,
            windowMinutes: 29,
            stepFree: false
        )
        XCTAssertEqual(over, .exceedsWindow(totalMinutes: 30))
    }

    func testMissingWalkingTimesStayUnverifiedAndStepFreeSuppressesFit() {
        XCTAssertEqual(
            ExploreMatching.evaluateFit(
                activityMinutes: 15,
                outboundMinutes: nil,
                returnMinutes: 4,
                windowMinutes: 60,
                stepFree: false
            ),
            .unverified
        )
        XCTAssertEqual(
            ExploreMatching.evaluateFit(
                activityMinutes: 15,
                outboundMinutes: 3,
                returnMinutes: 3,
                windowMinutes: 60,
                stepFree: true
            ),
            .suppressedForStepFree
        )
    }

    func testMatchUsesStraightLineDistanceAndLinkedPortableQuest() {
        let quest = snapshot(
            id: "portable-1",
            title: "Watch the trees for five minutes",
            description: "Stand in a park and observe.",
            category: "outdoors",
            minutes: 15
        )
        let park = place(id: "p1", name: "City Park", kind: .park, lat: 38.7230, lng: -9.1393)
        let matches = ExploreMatching.match(
            places: [park],
            quests: [quest],
            origin: origin,
            radiusM: 2000,
            windowMinutes: 60,
            stepFree: false,
            walking: ["p1": (outbound: 4, inbound: 4)]
        )
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches[0].quest.id, "portable-1")
        XCTAssertEqual(matches[0].place.name, "City Park")
        XCTAssertGreaterThan(matches[0].straightLineM, 0)
        XCTAssertEqual(matches[0].fit, .fits(totalMinutes: 28))
    }

    private func snapshot(
        id: String,
        title: String,
        description: String,
        category: String,
        minutes: Int
    ) -> ExploreQuestSnapshot {
        ExploreQuestSnapshot(
            id: id,
            title: title,
            description: description,
            category: category,
            minutes: minutes,
            totalMinutes: minutes,
            xp: 50,
            stepFree: false
        )
    }

    private func place(
        id: String,
        name: String,
        kind: ExploreMatching.PlaceKind,
        lat: Double,
        lng: Double
    ) -> ExplorePlace {
        ExplorePlace(id: id, name: name, kind: kind, point: ExplorePoint(lat: lat, lng: lng))
    }

    private func point(atMeters meters: Double, from origin: ExplorePoint) -> ExplorePoint {
        let deltaLat = (meters / ExploreMatching.earthRadiusM) * 180 / .pi
        return ExplorePoint(lat: origin.lat + deltaLat, lng: origin.lng)
    }
}
