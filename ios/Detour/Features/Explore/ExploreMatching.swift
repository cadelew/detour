import Foundation
import MapKit

enum ExploreMatching {
    static let walkingMetersPerMinute = 70.0
    static let bufferMinutes = 5
    static let earthRadiusM = 6_371_000.0
    static let minSearchRadiusM = 100
    static let maxSearchRadiusM = 5_000

    enum PlaceKind: String, CaseIterable, Equatable, Hashable, Sendable {
        case park
        case nationalPark
        case beach
        case cafe
        case restaurant
        case bakery
        case museum
        case theater
        case library
        case stadium
        case fitnessCenter

        var poiCategory: MKPointOfInterestCategory {
            switch self {
            case .park: return .park
            case .nationalPark: return .nationalPark
            case .beach: return .beach
            case .cafe: return .cafe
            case .restaurant: return .restaurant
            case .bakery: return .bakery
            case .museum: return .museum
            case .theater: return .theater
            case .library: return .library
            case .stadium: return .stadium
            case .fitnessCenter: return .fitnessCenter
            }
        }

        static func from(poi category: MKPointOfInterestCategory?) -> PlaceKind? {
            guard let category else { return nil }
            return allCases.first { $0.poiCategory == category }
        }
    }

    static func searchRadiusM(profileRadiusM: Int) -> Int {
        min(max(profileRadiusM, minSearchRadiusM), maxSearchRadiusM)
    }

    static func haversineMeters(from: ExplorePoint, to: ExplorePoint) -> Double {
        let lat1 = from.lat * .pi / 180
        let lat2 = to.lat * .pi / 180
        let dLat = (to.lat - from.lat) * .pi / 180
        let dLng = (to.lng - from.lng) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1) * cos(lat2) * sin(dLng / 2) * sin(dLng / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadiusM * c
    }

    static func roundedStraightLineM(from: ExplorePoint, to: ExplorePoint) -> Int {
        Int(haversineMeters(from: from, to: to).rounded())
    }

    static func walkingMinutes(distanceM: Double) -> Int {
        guard distanceM > 0 else { return 0 }
        return Int(ceil(distanceM / walkingMetersPerMinute))
    }

    static func walkingMinutes(travelTime: TimeInterval) -> Int {
        guard travelTime > 0 else { return 0 }
        return Int(ceil(travelTime / 60.0))
    }

    static func totalMinutes(activity: Int, outbound: Int, inbound: Int) -> Int {
        activity + outbound + inbound + bufferMinutes
    }

    static func kinds(for quest: ExploreQuestSnapshot) -> Set<PlaceKind> {
        let text = "\(quest.title) \(quest.description)".lowercased()
        if isHomeBound(text) {
            return []
        }

        switch quest.category {
        case "outdoors":
            return [.park, .nationalPark, .beach]
        case "food":
            return foodKinds(in: text)
        case "culture":
            return cultureKinds(in: text)
        case "creative":
            return [.park, .museum]
        case "social":
            return socialKinds(in: text)
        case "sports":
            return [.stadium, .fitnessCenter, .park]
        default:
            return []
        }
    }

    static func isCompatible(place: ExplorePlace, quest: ExploreQuestSnapshot) -> Bool {
        kinds(for: quest).contains(place.kind)
    }

    static func verifiedPlaces(
        _ places: [ExplorePlace],
        origin: ExplorePoint,
        radiusM: Int
    ) -> [ExplorePlace] {
        places.filter { place in
            guard !place.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            guard place.point.isValid else { return false }
            return haversineMeters(from: origin, to: place.point) <= Double(radiusM)
        }
    }

    static func evaluateFit(
        activityMinutes: Int,
        outboundMinutes: Int?,
        returnMinutes: Int?,
        windowMinutes: Int,
        stepFree: Bool
    ) -> ExploreFit {
        if stepFree {
            return .suppressedForStepFree
        }
        guard let outboundMinutes, let returnMinutes else {
            return .unverified
        }
        let total = totalMinutes(activity: activityMinutes, outbound: outboundMinutes, inbound: returnMinutes)
        if total <= windowMinutes {
            return .fits(totalMinutes: total)
        }
        return .exceedsWindow(totalMinutes: total)
    }

    static func match(
        places: [ExplorePlace],
        quests: [ExploreQuestSnapshot],
        origin: ExplorePoint,
        radiusM: Int,
        windowMinutes: Int,
        stepFree: Bool,
        walking: [String: (outbound: Int, inbound: Int)] = [:]
    ) -> [ExploreMatch] {
        let verified = verifiedPlaces(places, origin: origin, radiusM: radiusM)
        var matches: [ExploreMatch] = []
        for place in verified {
            guard let quest = quests.first(where: { isCompatible(place: place, quest: $0) }) else {
                continue
            }
            let times = walking[place.id]
            let fit = evaluateFit(
                activityMinutes: quest.minutes,
                outboundMinutes: times?.outbound,
                returnMinutes: times?.inbound,
                windowMinutes: windowMinutes,
                stepFree: stepFree || quest.stepFree
            )
            matches.append(
                ExploreMatch(
                    place: place,
                    quest: quest,
                    straightLineM: roundedStraightLineM(from: origin, to: place.point),
                    outboundMinutes: times?.outbound,
                    returnMinutes: times?.inbound,
                    fit: fit
                )
            )
        }
        return matches
    }

    static func neededKinds(for quests: [ExploreQuestSnapshot]) -> Set<PlaceKind> {
        quests.reduce(into: Set<PlaceKind>()) { $0.formUnion(kinds(for: $1)) }
    }

    private static func isHomeBound(_ text: String) -> Bool {
        containsAny(text, [
            "already on hand",
            "on hand",
            "at home",
            "in your kitchen",
            "from your kitchen",
            "foods you already",
            "already have",
            "where you are sitting"
        ])
    }

    private static func foodKinds(in text: String) -> Set<PlaceKind> {
        var kinds = Set<PlaceKind>()
        if containsAny(text, ["cafe", "café", "coffee", "tea shop"]) {
            kinds.insert(.cafe)
        }
        if containsAny(text, ["bakery", "pastry", "bread"]) {
            kinds.insert(.bakery)
        }
        if containsAny(text, ["restaurant", "dinner", "lunch", "menu"]) {
            kinds.insert(.restaurant)
        }
        if containsAny(text, ["market", "grocer"]) {
            kinds.insert(.bakery)
            kinds.insert(.cafe)
        }
        return kinds
    }

    private static func cultureKinds(in text: String) -> Set<PlaceKind> {
        var kinds = Set<PlaceKind>()
        if containsAny(text, ["museum", "gallery", "exhibit"]) {
            kinds.insert(.museum)
        }
        if containsAny(text, ["theater", "theatre", "show", "performance"]) {
            kinds.insert(.theater)
        }
        if containsAny(text, ["library", "book"]) {
            kinds.insert(.library)
        }
        return kinds.isEmpty ? [.museum, .theater, .library] : kinds
    }

    private static func socialKinds(in text: String) -> Set<PlaceKind> {
        var kinds: Set<PlaceKind> = [.park]
        if containsAny(text, ["cafe", "café", "coffee"]) {
            kinds.insert(.cafe)
        }
        return kinds
    }

    private static func containsAny(_ text: String, _ needles: [String]) -> Bool {
        needles.contains { text.contains($0) }
    }
}
