import Foundation

/// Wire profile. Field order matches the frozen contract.
struct Profile: Codable, Equatable, Sendable {
    var handle: String
    var interests: [String]
    var origin: String
    var minutes: Int
    var budgetCents: Int
    var radiusM: Int
    var stepFree: Bool

    static let interestChoices = ["outdoors", "culture", "creative", "food", "social", "sports"]
    static let originChoices = ["anywhere", "campus", "downtown", "southside"]
    static let legacyOriginChoices = ["campus", "downtown", "southside"]
    static let minuteChoices = [15, 30, 60, 120]
    static let portableOrigin = "anywhere"

    static let defaults = Profile(
        handle: "",
        interests: ["outdoors", "culture", "creative"],
        origin: portableOrigin,
        minutes: 60,
        budgetCents: 1500,
        radiusM: 2000,
        stepFree: false
    )

    var normalizedHandle: String {
        handle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var isHandleValid: Bool {
        let value = normalizedHandle
        guard (3...20).contains(value.count) else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            (scalar >= "a" && scalar <= "z") || (scalar >= "0" && scalar <= "9") || scalar == "_"
        }
    }

    var uniqueInterests: [String] {
        var seen = Set<String>()
        return interests.filter { seen.insert($0).inserted }
    }

    var isComplete: Bool {
        isHandleValid
            && (3...5).contains(uniqueInterests.count)
            && uniqueInterests.allSatisfy { Self.interestChoices.contains($0) }
            && Self.originChoices.contains(origin)
            && Self.minuteChoices.contains(minutes)
            && (0...10_000).contains(budgetCents)
            && (100...5_000).contains(radiusM)
    }

    var isPortableOrigin: Bool { origin == Self.portableOrigin }

    func replacingHandleWithNormalized() -> Profile {
        var copy = self
        copy.handle = normalizedHandle
        copy.interests = uniqueInterests
        return copy
    }

    /// New saves from this client use portable origin. Existing legacy origins stay until the user saves again from onboarding defaults.
    func preparedForNewSave() -> Profile {
        var copy = replacingHandleWithNormalized()
        copy.origin = Self.portableOrigin
        return copy
    }
}

struct Me: Codable, Equatable, Sendable {
    var id: String
    var profile: Profile?
    var alien: Companion? = nil
}

extension Me {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        profile = try values.decodeIfPresent(Profile.self, forKey: .profile)
        // A kind this version can't draw is the same as none, not a failed sign-in.
        alien = try? values.decodeIfPresent(Companion.self, forKey: .alien)
    }
}
