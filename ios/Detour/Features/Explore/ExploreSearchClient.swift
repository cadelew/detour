import Foundation
import MapKit

protocol ExploreSearching: AnyObject {
    func searchOrigin(query: String) async throws -> ExploreSearchHit?
    func nearbyPlaces(
        origin: ExplorePoint,
        radiusM: Int,
        kinds: Set<ExploreMatching.PlaceKind>
    ) async throws -> [ExplorePlace]
    func walkingMinutes(from: ExplorePoint, to: ExplorePoint) async throws -> (outbound: Int, inbound: Int)?
}

enum ExploreSearchError: Error, Equatable {
    case emptyQuery
    case failed
}

@MainActor
final class ExploreSearchClient: ExploreSearching {
    func searchOrigin(query: String) async throws -> ExploreSearchHit? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ExploreSearchError.emptyQuery }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.resultTypes = [.address, .pointOfInterest]
        let response = try await MKLocalSearch(request: request).start()
        guard let item = response.mapItems.first else { return nil }
        let point = ExplorePoint(item.placemark.coordinate)
        guard point.isValid else { return nil }
        let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return ExploreSearchHit(name: name.isEmpty ? trimmed : name, point: point)
    }

    func nearbyPlaces(
        origin: ExplorePoint,
        radiusM: Int,
        kinds: Set<ExploreMatching.PlaceKind>
    ) async throws -> [ExplorePlace] {
        guard origin.isValid, !kinds.isEmpty else { return [] }
        let request = MKLocalPointsOfInterestRequest(
            center: origin.coordinate,
            radius: CLLocationDistance(radiusM)
        )
        request.pointOfInterestFilter = MKPointOfInterestFilter(
            including: kinds.map(\.poiCategory)
        )
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems.compactMap { item in
            guard let kind = ExploreMatching.PlaceKind.from(poi: item.pointOfInterestCategory) else {
                return nil
            }
            guard kinds.contains(kind) else { return nil }
            let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else { return nil }
            let point = ExplorePoint(item.placemark.coordinate)
            guard point.isValid else { return nil }
            return ExplorePlace(
                id: "\(name)|\(String(format: "%.5f", point.lat))|\(String(format: "%.5f", point.lng))",
                name: name,
                kind: kind,
                point: point
            )
        }
    }

    func walkingMinutes(from: ExplorePoint, to: ExplorePoint) async throws -> (outbound: Int, inbound: Int)? {
        async let outbound = travelMinutes(from: from, to: to)
        async let inbound = travelMinutes(from: to, to: from)
        guard let out = try await outbound, let back = try await inbound else {
            return nil
        }
        return (out, back)
    }

    private func travelMinutes(from: ExplorePoint, to: ExplorePoint) async throws -> Int? {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: from.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: to.coordinate))
        request.transportType = .walking
        request.requestsAlternateRoutes = false
        let response = try await MKDirections(request: request).calculate()
        guard let route = response.routes.first else { return nil }
        return ExploreMatching.walkingMinutes(travelTime: route.expectedTravelTime)
    }
}
