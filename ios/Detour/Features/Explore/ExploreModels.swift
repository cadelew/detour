import CoreLocation
import Foundation
import MapKit

struct ExplorePoint: Equatable, Hashable, Sendable {
    var lat: Double
    var lng: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    init(lat: Double, lng: Double) {
        self.lat = lat
        self.lng = lng
    }

    init(_ coordinate: CLLocationCoordinate2D) {
        self.lat = coordinate.latitude
        self.lng = coordinate.longitude
    }

    var isValid: Bool {
        lat.isFinite && lng.isFinite && (-90...90).contains(lat) && (-180...180).contains(lng)
    }
}

enum ExploreOriginSource: String, Equatable, Sendable {
    case search
    case pin
    case location
}

struct ExploreOrigin: Equatable, Sendable {
    var source: ExploreOriginSource
    var point: ExplorePoint
    var label: String
    var approximate: Bool
}

struct ExploreSearchHit: Equatable, Sendable {
    var name: String
    var point: ExplorePoint
}

struct ExplorePlace: Equatable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var kind: ExploreMatching.PlaceKind
    var point: ExplorePoint
}

struct ExploreQuestSnapshot: Equatable, Hashable, Sendable {
    var id: String
    var title: String
    var description: String
    var category: String
    var minutes: Int
    var totalMinutes: Int
    var xp: Int
    var stepFree: Bool

    init(quest: Quest) {
        id = quest.id
        title = quest.title
        description = quest.description
        category = quest.category
        minutes = quest.minutes
        totalMinutes = quest.totalMinutes
        xp = quest.xp
        stepFree = quest.stepFree
    }

    init(
        id: String,
        title: String,
        description: String,
        category: String,
        minutes: Int,
        totalMinutes: Int,
        xp: Int,
        stepFree: Bool
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.category = category
        self.minutes = minutes
        self.totalMinutes = totalMinutes
        self.xp = xp
        self.stepFree = stepFree
    }
}

enum ExploreFit: Equatable, Sendable {
    case fits(totalMinutes: Int)
    case unverified
    case exceedsWindow(totalMinutes: Int)
    case suppressedForStepFree
}

struct ExploreMatch: Equatable, Identifiable, Sendable {
    var place: ExplorePlace
    var quest: ExploreQuestSnapshot
    var straightLineM: Int
    var outboundMinutes: Int?
    var returnMinutes: Int?
    var fit: ExploreFit

    var id: String { "\(place.id)-\(quest.id)" }
}

enum ExploreAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case restricted
    case authorized
}

enum ExploreLocationStatus: Equatable, Sendable {
    case idle
    case requesting
    case ready(approximate: Bool)
    case denied
    case unavailable
}

struct ExploreFix: Equatable, Sendable {
    var point: ExplorePoint
    var approximate: Bool
    var horizontalAccuracy: Double
}

extension Quest {
    var exploreSnapshot: ExploreQuestSnapshot {
        ExploreQuestSnapshot(quest: self)
    }
}
