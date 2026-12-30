import Foundation
import Observation

@MainActor
@Observable
final class ExploreSession {
    private(set) var generation = 0
    private(set) var userId = ""
    private(set) var origin: ExploreOrigin?
    private(set) var places: [ExplorePlace] = []
    private(set) var matches: [ExploreMatch] = []
    var selectedMatchId: String?
    private(set) var locationStatus: ExploreLocationStatus = .idle
    private(set) var searchMessage: String?
    private(set) var isSearching = false
    private(set) var lastQuery = ""
    private(set) var requestedLocation = false
    private var walkingByPlace: [String: (outbound: Int, inbound: Int)] = [:]

    private let locator: any ExploreLocating
    private let searcher: any ExploreSearching

    init(
        locator: (any ExploreLocating)? = nil,
        searcher: (any ExploreSearching)? = nil
    ) {
        self.locator = locator ?? ExploreLocationClient()
        self.searcher = searcher ?? ExploreSearchClient()
    }

    var selectedMatch: ExploreMatch? {
        matches.first { $0.id == selectedMatchId } ?? matches.first
    }

    var usesDeviceLocation: Bool {
        origin?.source == .location
    }

    func bind(userId: String) {
        guard self.userId != userId else { return }
        self.userId = userId
        clearMemory()
    }

    func reset() {
        clearMemory()
    }

    func search(query: String, quests: [ExploreQuestSnapshot], radiusM: Int, windowMinutes: Int, stepFree: Bool) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchMessage = "Enter a city, park, or address to search."
            return
        }
        let token = bump()
        lastQuery = trimmed
        isSearching = true
        searchMessage = nil
        locationStatus = origin?.source == .location ? locationStatus : .idle
        do {
            let hit = try await searcher.searchOrigin(query: trimmed)
            guard isCurrent(token) else { return }
            guard let hit else {
                isSearching = false
                searchMessage = "Apple Maps did not find that place. Try another search or drop a pin."
                return
            }
            origin = ExploreOrigin(source: .search, point: hit.point, label: hit.name, approximate: false)
            await refreshPlaces(
                token: token,
                quests: quests,
                radiusM: radiusM,
                windowMinutes: windowMinutes,
                stepFree: stepFree
            )
        } catch {
            guard isCurrent(token) else { return }
            isSearching = false
            searchMessage = "Apple Maps search is unavailable. Self-guided quests are still below."
        }
    }

    func dropPin(
        _ point: ExplorePoint,
        quests: [ExploreQuestSnapshot],
        radiusM: Int,
        windowMinutes: Int,
        stepFree: Bool
    ) async {
        guard point.isValid else { return }
        let token = bump()
        isSearching = true
        searchMessage = nil
        origin = ExploreOrigin(source: .pin, point: point, label: "Dropped pin", approximate: false)
        locationStatus = .idle
        await refreshPlaces(
            token: token,
            quests: quests,
            radiusM: radiusM,
            windowMinutes: windowMinutes,
            stepFree: stepFree
        )
    }

    func useMyLocation(
        quests: [ExploreQuestSnapshot],
        radiusM: Int,
        windowMinutes: Int,
        stepFree: Bool
    ) async {
        let token = bump()
        requestedLocation = true
        locationStatus = .requesting
        searchMessage = nil
        isSearching = true

        guard locator.servicesEnabled else {
            guard isCurrent(token) else { return }
            locationStatus = .unavailable
            isSearching = false
            searchMessage = "Location is unavailable on this device. Search or drop a pin instead."
            return
        }

        var status = locator.authorization
        if status == .notDetermined {
            status = await locator.requestWhenInUse()
            guard isCurrent(token) else { return }
        }

        switch status {
        case .denied, .restricted:
            locationStatus = .denied
            isSearching = false
            searchMessage = "Location is off. Search anywhere or drop a pin without GPS."
            return
        case .notDetermined:
            locationStatus = .denied
            isSearching = false
            searchMessage = "Location permission was not granted. Search or drop a pin instead."
            return
        case .authorized:
            break
        }

        do {
            let fix = try await locator.requestOneFix()
            guard isCurrent(token) else { return }
            origin = ExploreOrigin(
                source: .location,
                point: fix.point,
                label: fix.approximate ? "Approximate location" : "Current location",
                approximate: fix.approximate
            )
            locationStatus = .ready(approximate: fix.approximate)
            await refreshPlaces(
                token: token,
                quests: quests,
                radiusM: radiusM,
                windowMinutes: windowMinutes,
                stepFree: stepFree
            )
        } catch ExploreLocationError.denied {
            guard isCurrent(token) else { return }
            locationStatus = .denied
            isSearching = false
            searchMessage = "Location is off. Search anywhere or drop a pin without GPS."
        } catch {
            guard isCurrent(token) else { return }
            locationStatus = .unavailable
            isSearching = false
            searchMessage = "A location fix was unavailable. Search or drop a pin instead."
        }
    }

    func rematch(
        quests: [ExploreQuestSnapshot],
        radiusM: Int,
        windowMinutes: Int,
        stepFree: Bool,
        walking: [String: (outbound: Int, inbound: Int)]? = nil
    ) {
        guard let origin else {
            matches = []
            selectedMatchId = nil
            return
        }
        if let walking {
            walkingByPlace = walking
        }
        matches = ExploreMatching.match(
            places: places,
            quests: quests,
            origin: origin.point,
            radiusM: radiusM,
            windowMinutes: windowMinutes,
            stepFree: stepFree,
            walking: walkingByPlace
        )
        if let selectedMatchId, matches.contains(where: { $0.id == selectedMatchId }) {
            return
        }
        selectedMatchId = matches.first?.id
    }

    func applySearchResultsForTesting(
        token: Int,
        origin: ExploreOrigin,
        places: [ExplorePlace],
        quests: [ExploreQuestSnapshot],
        radiusM: Int,
        windowMinutes: Int,
        stepFree: Bool
    ) {
        guard isCurrent(token) else { return }
        self.origin = origin
        self.places = places
        walkingByPlace = [:]
        rematch(quests: quests, radiusM: radiusM, windowMinutes: windowMinutes, stepFree: stepFree)
        isSearching = false
    }

    func currentGeneration() -> Int { generation }

    private func refreshPlaces(
        token: Int,
        quests: [ExploreQuestSnapshot],
        radiusM: Int,
        windowMinutes: Int,
        stepFree: Bool
    ) async {
        guard let origin else {
            isSearching = false
            return
        }
        let kinds = ExploreMatching.neededKinds(for: quests)
        do {
            let found = try await searcher.nearbyPlaces(
                origin: origin.point,
                radiusM: radiusM,
                kinds: kinds
            )
            guard isCurrent(token) else { return }
            places = ExploreMatching.verifiedPlaces(found, origin: origin.point, radiusM: radiusM)
            var walking: [String: (outbound: Int, inbound: Int)] = [:]
            if !stepFree {
                for place in places {
                    guard isCurrent(token) else { return }
                    if let times = try? await searcher.walkingMinutes(from: origin.point, to: place.point) {
                        walking[place.id] = times
                    }
                }
            }
            guard isCurrent(token) else { return }
            rematch(
                quests: quests,
                radiusM: radiusM,
                windowMinutes: windowMinutes,
                stepFree: stepFree,
                walking: walking
            )
            if matches.isEmpty {
                searchMessage = places.isEmpty
                    ? "No matching real places nearby. Self-guided quests are still available."
                    : "Nearby places did not match these quests. Self-guided choices stay below."
            } else {
                searchMessage = nil
            }
            isSearching = false
        } catch {
            guard isCurrent(token) else { return }
            places = []
            matches = []
            selectedMatchId = nil
            isSearching = false
            searchMessage = "Nearby Apple Maps results are unavailable. Self-guided quests are still below."
        }
    }

    private func bump() -> Int {
        generation += 1
        return generation
    }

    private func isCurrent(_ token: Int) -> Bool {
        token == generation
    }

    private func clearMemory() {
        generation += 1
        origin = nil
        places = []
        matches = []
        selectedMatchId = nil
        locationStatus = .idle
        searchMessage = nil
        isSearching = false
        lastQuery = ""
        requestedLocation = false
        walkingByPlace = [:]
    }
}
