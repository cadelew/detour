import SwiftUI

/// Where a wearable goes. An alien wears one thing in each.
enum WearableSlot: String, CaseIterable, Sendable { case hat, glasses, neck }

enum Hat: String, CaseIterable, Codable, Sendable {
    case beanie, cap, flower, crown

    var slot: WearableSlot { .hat }
    var displayName: String { rawValue.capitalized }
}

enum Glasses: String, CaseIterable, Codable, Sendable {
    case round, shades, hearts, stars

    var slot: WearableSlot { .glasses }
    var displayName: String {
        switch self {
        case .round: return "Specs"
        case .shades: return "Shades"
        case .hearts: return "Hearts"
        case .stars: return "Stars"
        }
    }
}

enum Neckwear: String, CaseIterable, Codable, Sendable {
    case scarf, bow, bandana, medal

    var slot: WearableSlot { .neck }
    var displayName: String { self == .bow ? "Bow tie" : rawValue.capitalized }
}

/// What an alien has on. Ids are unique across slots.
struct Outfit: Codable, Equatable, Hashable, Sendable {
    var hat: Hat?
    var glasses: Glasses?
    var neck: Neckwear?

    static let none = Outfit()

    /// Ids of everything worn.
    var items: [String] { [hat?.rawValue, glasses?.rawValue, neck?.rawValue].compactMap { $0 } }
}

extension Outfit {
    private enum CodingKeys: String, CodingKey { case hat, glasses, neck }

    /// An id this version can't draw leaves that slot empty rather than losing the alien.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func worn<Item: RawRepresentable>(_ key: CodingKeys) -> Item? where Item.RawValue == String {
            (try? values.decodeIfPresent(String.self, forKey: key)).flatMap { Item(rawValue: $0) }
        }
        self.init(hat: worn(.hat), glasses: worn(.glasses), neck: worn(.neck))
    }

    /// Empty slots go up as nulls: the server reads a missing outfit as "leave it alone".
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(hat, forKey: .hat)
        try values.encode(glasses, forKey: .glasses)
        try values.encode(neck, forKey: .neck)
    }
}

/// One wearable on its own, centred in a square, for shop tiles.
struct WearableArt: View {
    let item: String

    var body: some View {
        Canvas { context, size in
            DenDrawing.wearable(item, in: context, size: size)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
