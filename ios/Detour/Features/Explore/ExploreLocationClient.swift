import CoreLocation
import Foundation

protocol ExploreLocating: AnyObject {
    var authorization: ExploreAuthorization { get }
    var isApproximate: Bool { get }
    var servicesEnabled: Bool { get }
    func requestWhenInUse() async -> ExploreAuthorization
    func requestOneFix() async throws -> ExploreFix
}

enum ExploreLocationError: Error, Equatable {
    case denied
    case unavailable
    case invalidFix
}

@MainActor
final class ExploreLocationClient: NSObject, ExploreLocating, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var authContinuation: CheckedContinuation<ExploreAuthorization, Never>?
    private var fixContinuation: CheckedContinuation<ExploreFix, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = kCLDistanceFilterNone
    }

    var authorization: ExploreAuthorization {
        Self.map(manager.authorizationStatus)
    }

    var isApproximate: Bool {
        manager.accuracyAuthorization == .reducedAccuracy
    }

    var servicesEnabled: Bool {
        CLLocationManager.locationServicesEnabled()
    }

    func requestWhenInUse() async -> ExploreAuthorization {
        let current = authorization
        if current != .notDetermined {
            return current
        }
        return await withCheckedContinuation { continuation in
            authContinuation = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    func requestOneFix() async throws -> ExploreFix {
        guard servicesEnabled else { throw ExploreLocationError.unavailable }
        switch authorization {
        case .denied, .restricted:
            throw ExploreLocationError.denied
        case .notDetermined:
            throw ExploreLocationError.denied
        case .authorized:
            break
        }
        return try await withCheckedThrowingContinuation { continuation in
            if let existing = fixContinuation {
                existing.resume(throwing: ExploreLocationError.unavailable)
            }
            fixContinuation = continuation
            manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.finishAuthorizationIfNeeded()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            self.finishFix(locations.last)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.failFix(error)
        }
    }

    private func finishAuthorizationIfNeeded() {
        guard let continuation = authContinuation else { return }
        let status = authorization
        if status == .notDetermined { return }
        authContinuation = nil
        continuation.resume(returning: status)
    }

    private func finishFix(_ location: CLLocation?) {
        guard let continuation = fixContinuation else { return }
        fixContinuation = nil
        guard let location else {
            continuation.resume(throwing: ExploreLocationError.invalidFix)
            return
        }
        let point = ExplorePoint(location.coordinate)
        guard point.isValid, location.horizontalAccuracy >= 0 else {
            continuation.resume(throwing: ExploreLocationError.invalidFix)
            return
        }
        continuation.resume(
            returning: ExploreFix(
                point: point,
                approximate: isApproximate,
                horizontalAccuracy: location.horizontalAccuracy
            )
        )
    }

    private func failFix(_ error: Error) {
        guard let continuation = fixContinuation else { return }
        fixContinuation = nil
        if let clError = error as? CLError, clError.code == .denied {
            continuation.resume(throwing: ExploreLocationError.denied)
        } else {
            continuation.resume(throwing: ExploreLocationError.unavailable)
        }
    }

    private static func map(_ status: CLAuthorizationStatus) -> ExploreAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorizedAlways, .authorizedWhenInUse: return .authorized
        @unknown default: return .denied
        }
    }
}
