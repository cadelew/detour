import Foundation

/// What the dress-up room decides, with no views: what is tried on, what it costs and what the button says.
enum ShopSlot: String, CaseIterable, Sendable {
    case coat, hat, glasses, neck

    var title: String {
        switch self {
        case .coat: return "Coats"
        case .hat: return "Hats"
        case .glasses: return "Glasses"
        case .neck: return "Neck"
        }
    }
}

enum ShopItem: Hashable, Sendable {
    case coat(AlienCoat)
    case hat(Hat)
    case glasses(Glasses)
    case neck(Neckwear)

    /// The id on the wire. Unique across coats and wearables.
    var id: String {
        switch self {
        case .coat(let coat): return coat.rawValue
        case .hat(let hat): return hat.rawValue
        case .glasses(let glasses): return glasses.rawValue
        case .neck(let neck): return neck.rawValue
        }
    }

    var name: String {
        switch self {
        case .coat(let coat): return coat == .original ? "Classic" : coat.rawValue.capitalized
        case .hat(let hat): return hat.displayName
        case .glasses(let glasses): return glasses.displayName
        case .neck(let neck): return neck.displayName
        }
    }

    static func all(in slot: ShopSlot) -> [ShopItem] {
        switch slot {
        case .coat: return AlienCoat.allCases.map(ShopItem.coat)
        case .hat: return Hat.allCases.map(ShopItem.hat)
        case .glasses: return Glasses.allCases.map(ShopItem.glasses)
        case .neck: return Neckwear.allCases.map(ShopItem.neck)
        }
    }
}

/// A coat and clothes, worn for real or only being tried on.
struct ShopLook: Equatable, Sendable {
    var coat: AlienCoat
    var outfit = Outfit.none

    func has(_ item: ShopItem) -> Bool {
        switch item {
        case .coat(let coat): return self.coat == coat
        case .hat(let hat): return outfit.hat == hat
        case .glasses(let glasses): return outfit.glasses == glasses
        case .neck(let neck): return outfit.neck == neck
        }
    }

    /// This look with `item` put on, as a drop does. Never takes anything off.
    func wearing(_ item: ShopItem) -> ShopLook {
        var look = self
        switch item {
        case .coat(let coat): look.coat = coat
        case .hat(let hat): look.outfit.hat = hat
        case .glasses(let glasses): look.outfit.glasses = glasses
        case .neck(let neck): look.outfit.neck = neck
        }
        return look
    }

    /// What a tap does: puts `item` on, or takes it off if it is on. An alien always has a coat,
    /// so a tried coat goes back to the worn one.
    func tapping(_ item: ShopItem, worn: ShopLook) -> ShopLook {
        guard has(item) else { return wearing(item) }
        var look = self
        switch item {
        case .coat: look.coat = worn.coat
        case .hat: look.outfit.hat = nil
        case .glasses: look.outfit.glasses = nil
        case .neck: look.outfit.neck = nil
        }
        return look
    }
}

/// The one main button under the room.
enum ShopAction: Equatable {
    /// Nothing differs from what is worn.
    case wearing
    /// Everything tried on is already owned.
    case wear
    /// `items` are the unowned pieces only.
    case buy(items: [String], total: Int)
    case save(total: Int, coins: Int)
    /// A piece has no price, so it can't be bought. Never treated as free.
    case unavailable
}

struct ShopRules {
    var wallet: Wallet
    var worn: ShopLook

    /// A server without clothes sends no item prices; then only coats are shown.
    var slots: [ShopSlot] { wallet.itemPrices.isEmpty ? [.coat] : ShopSlot.allCases }

    func owns(_ item: ShopItem) -> Bool {
        if worn.has(item) { return true }
        if case .coat(let coat) = item { return coat == .original || wallet.ownedCoats.contains(item.id) }
        return wallet.ownedItems.contains(item.id)
    }

    /// Zero if owned, nil if the server gave no price.
    func price(_ item: ShopItem) -> Int? {
        if owns(item) { return 0 }
        if case .coat = item { return wallet.coatPrices[item.id] }
        return wallet.itemPrices[item.id]
    }

    func unowned(in look: ShopLook) -> [ShopItem] {
        var items: [ShopItem] = [.coat(look.coat)]
        if let hat = look.outfit.hat { items.append(.hat(hat)) }
        if let glasses = look.outfit.glasses { items.append(.glasses(glasses)) }
        if let neck = look.outfit.neck { items.append(.neck(neck)) }
        return items.filter { !owns($0) }
    }

    func action(for look: ShopLook) -> ShopAction {
        guard look != worn else { return .wearing }
        let missing = unowned(in: look)
        guard !missing.isEmpty else { return .wear }
        let prices = missing.compactMap(price)
        guard prices.count == missing.count else { return .unavailable }
        let total = prices.reduce(0, +)
        return wallet.coins >= total
            ? .buy(items: missing.map(\.id), total: total)
            : .save(total: total, coins: wallet.coins)
    }

    /// A surprise to try on, never the one already showing. Only things that are owned or have a price.
    func shuffle(from current: ShopLook, using random: inout some RandomNumberGenerator) -> ShopLook {
        func choices(_ slot: ShopSlot) -> [ShopItem] {
            slots.contains(slot) ? ShopItem.all(in: slot).filter { price($0) != nil } : []
        }
        let coats = choices(.coat)
        let clothes = [choices(.hat), choices(.glasses), choices(.neck)]
        // A handful of tries is plenty: a repeat is one chance in hundreds, or in five with coats only.
        for _ in 0..<20 {
            var look = ShopLook(coat: current.coat)
            if let coat = coats.randomElement(using: &random) { look = look.wearing(coat) }
            for items in clothes {
                // One extra roll leaves the slot bare.
                let roll = Int.random(in: 0...items.count, using: &random)
                if roll < items.count { look = look.wearing(items[roll]) }
            }
            if look != current { return look }
        }
        return current
    }
}
