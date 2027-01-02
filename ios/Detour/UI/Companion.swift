import SwiftUI

enum AlienCoat: String, CaseIterable, Codable, Sendable {
    case original, moss, bubblegum, grape, mint

    /// Fill and shade. The original coat keeps the alien's own colors.
    var colors: (color: Color, shade: Color)? {
        switch self {
        case .original: return nil
        case .moss: return (Color(denHex: 0x9CCB6B), Color(denHex: 0x7FB04F))
        case .bubblegum: return (Color(denHex: 0xF39BC4), Color(denHex: 0xDD7DAB))
        case .grape: return (Color(denHex: 0xA98BDB), Color(denHex: 0x8E70C2))
        case .mint: return (Color(denHex: 0x6CCBB8), Color(denHex: 0x4FB09D))
        }
    }
}

extension Alien {
    func look(_ coat: AlienCoat, outfit: Outfit = Outfit.none) -> AlienLook {
        var look = look
        look.outfit = outfit
        if let colors = coat.colors { (look.color, look.shade) = colors }
        return look
    }
}

/// The alien that landed on your couch. You show it around Earth.
struct Companion: Codable, Equatable, Sendable {
    var alien: Alien
    var coat: AlienCoat
    var name: String
    var outfit = Outfit.none

    static let kinds = Alien.allCases.count * AlienCoat.allCases.count
    static let nameLimit = 14
    static let suggestions = ["Pickle", "Biscuit", "Mort", "Gubbins", "Waffles", "Doug", "Turnip", "Blip", "Soup", "Crumb", "Gerald", "Beans"]

    static func random() -> Companion {
        Companion(alien: .allCases.randomElement()!, coat: .allCases.randomElement()!, name: "")
    }

    static func suggestion(besides current: String) -> String {
        suggestions.filter { $0 != current }.randomElement()!
    }

    var look: AlienLook { alien.look(coat, outfit: outfit) }

    var trimmedName: String {
        String(name.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces).prefix(Self.nameLimit)).trimmingCharacters(in: .whitespaces)
    }

    /// For sentences, including ones shown before it has a name.
    var displayName: String { trimmedName.isEmpty ? "Your alien" : trimmedName }
}

extension Companion {
    private enum CodingKeys: String, CodingKey { case alien, coat, name, outfit }

    /// Aliens saved or sent before there were clothes have no outfit.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            alien: try values.decode(Alien.self, forKey: .alien),
            coat: try values.decode(AlienCoat.self, forKey: .coat),
            name: try values.decode(String.self, forKey: .name),
            outfit: (try? values.decodeIfPresent(Outfit.self, forKey: .outfit)) ?? Outfit.none
        )
    }
}

/// This phone's copy of your alien, with whose it is and whether their account has the latest.
struct CompanionStore {
    static let key = "detour.companion.v1"
    private static let ownerKey = "detour.companion.owner.v1"
    private static let unsyncedKey = "detour.companion.unsynced.v1"
    let defaults: UserDefaults

    var companion: Companion? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Companion.self, from: $0) }
    }

    /// Nil until someone signs in after it lands.
    var owner: String? { defaults.string(forKey: Self.ownerKey) }
    var unsynced: Bool { defaults.bool(forKey: Self.unsyncedKey) }

    /// An alien saved without a name gets one, so the app always has something to call it.
    @discardableResult
    func save(_ companion: Companion) -> Companion {
        var saved = companion
        saved.name = companion.trimmedName.isEmpty ? Companion.suggestion(besides: "") : companion.trimmedName
        if saved != self.companion { defaults.set(true, forKey: Self.unsyncedKey) }
        defaults.set(try? JSONEncoder().encode(saved), forKey: Self.key)
        return saved
    }

    /// Works out which alien belongs to the person who just signed in. The one on their account
    /// wins, unless they changed it here and the change hasn't been sent yet.
    func settle(for userId: String, account: Companion?) -> Companion {
        let mine = owner == userId
        defer { defaults.set(userId, forKey: Self.ownerKey) }
        if let account, !(mine && unsynced && companion != nil) {
            save(account)
            markSynced()
            return account
        }
        if let companion, mine || owner == nil {
            defaults.set(true, forKey: Self.unsyncedKey)
            return companion
        }
        // Someone else's alien lives here, or none does. This person gets their own.
        return save(.random())
    }

    func markSynced() { defaults.set(false, forKey: Self.unsyncedKey) }

    func clear() {
        for key in [Self.key, Self.ownerKey, Self.unsyncedKey] { defaults.removeObject(forKey: key) }
    }
}

/// Whose aliens you've already been introduced to on this phone.
struct MetAliensStore {
    let defaults: UserDefaults
    let userId: String

    private var key: String { "detour.met-aliens.v1.\(userId)" }

    var met: Set<String> { Set(defaults.stringArray(forKey: key) ?? []) }

    /// Crewmates whose alien you haven't met. Someone without one yet waits until they have it.
    func strangers(in members: [Member]) -> [Member] { Self.strangers(in: members, met: met, userId: userId) }

    static func strangers(in members: [Member], met: Set<String>, userId: String) -> [Member] {
        members.filter { $0.id != userId && $0.alien != nil && !met.contains($0.id) }
    }

    func meet(_ ids: [String]) {
        defaults.set(met.union(ids).sorted(), forKey: key)
    }

    func clear() { defaults.removeObject(forKey: key) }
}
