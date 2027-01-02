import SwiftUI

/// What the server says you have. Coins and owned outfits live there, not on the phone.
struct Wallet: Decodable, Equatable, Sendable {
    var coins: Int
    var xp: Int
    var ownedCoats: [String]
    var coatPrices: [String: Int]
    /// Wearables only, not coats.
    var ownedItems: [String] = []
    var itemPrices: [String: Int] = [:]
}

extension Wallet {
    private enum CodingKeys: String, CodingKey { case coins, xp, ownedCoats, coatPrices, ownedItems, itemPrices }

    /// A server without clothes yet leaves the last two out.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            coins: try values.decode(Int.self, forKey: .coins),
            xp: try values.decode(Int.self, forKey: .xp),
            ownedCoats: try values.decode([String].self, forKey: .ownedCoats),
            coatPrices: try values.decode([String: Int].self, forKey: .coatPrices),
            ownedItems: try values.decodeIfPresent([String].self, forKey: .ownedItems) ?? [],
            itemPrices: try values.decodeIfPresent([String: Int].self, forKey: .itemPrices) ?? [:]
        )
    }
}

enum WalletAPI {
    static func load(_ api: APIClient) async throws -> Wallet {
        try await api.send("GET", "/wallet")
    }

    static func buy(_ api: APIClient, coat: AlienCoat) async throws -> Wallet {
        try await api.send("POST", "/shop/coats/\(coat.rawValue)/buy", body: EmptyBody())
    }

    /// Coats and wearables together, all or nothing. Owned ones cost nothing, so retrying is safe.
    static func buy(_ api: APIClient, items: [String]) async throws -> Wallet {
        try await api.send("POST", "/shop/buy", body: ["items": items])
    }
}

/// How much of Earth your alien has seen.
enum GrowthStage: CaseIterable {
    case tourist, local, legend

    var title: String {
        switch self {
        case .tourist: return "Tourist"
        case .local: return "Local"
        case .legend: return "Legend"
        }
    }

    var threshold: Int {
        switch self {
        case .tourist: return 0
        case .local: return 1_000
        case .legend: return 5_000
        }
    }

    var next: GrowthStage? {
        switch self {
        case .tourist: return .local
        case .local: return .legend
        case .legend: return nil
        }
    }

    static func at(xp: Int) -> GrowthStage {
        allCases.last { xp >= $0.threshold } ?? .tourist
    }

    /// How far through this stage, from 0 to 1.
    static func progress(xp: Int) -> Double {
        let stage = at(xp: xp)
        guard let next = stage.next else { return 1 }
        return Double(xp - stage.threshold) / Double(next.threshold - stage.threshold)
    }
}

struct CoinLabel: View {
    var amount: Int
    var prefix = ""

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Theme.sun)
                .overlay(Circle().strokeBorder(Color(denHex: 0xD99A2B), lineWidth: 2))
                .frame(width: 14, height: 14)
            Text("\(prefix)\(amount)")
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(prefix)\(amount) coins")
    }
}

/// The stage your alien has reached and how far it is to the next.
struct StageBar: View {
    var xp: Int

    var body: some View {
        let stage = GrowthStage.at(xp: xp)
        VStack(spacing: 6) {
            HStack {
                Text(stage.title)
                Spacer()
                Text(stage.next.map { "\(xp) / \($0.threshold) XP" } ?? "\(xp) XP")
            }
            .font(Theme.body(.subheadline).weight(.bold))
            .foregroundStyle(Theme.plum)
            Capsule()
                .fill(.white)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.plum)
                            .frame(width: max(10, geo.size.width * GrowthStage.progress(xp: xp)))
                    }
                }
                .frame(height: 10)
        }
        .accessibilityElement(children: .combine)
    }
}
