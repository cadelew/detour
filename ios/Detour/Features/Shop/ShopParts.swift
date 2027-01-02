import SwiftUI

/// The picture of one thing for sale. Coats are shown on your own alien.
struct ShopItemArt: View {
    var item: ShopItem
    var alien: Alien

    var body: some View {
        if case .coat(let coat) = item {
            AlienView(alien: alien, coat: coat)
        } else {
            WearableArt(item: item.id)
        }
    }
}

/// One big tile in the tray. Lime while tried on, checked when worn for real.
struct ShopTile: View {
    var item: ShopItem
    var alien: Alien
    var worn: Bool
    var on: Bool
    /// Nil when owned.
    var price: Int?
    var tap: () -> Void

    private var trying: Bool { on && !worn }

    var body: some View {
        Button(action: tap) {
            VStack(spacing: 3) {
                ShopItemArt(item: item, alien: alien)
                    .frame(height: 50)
                Text(item.name)
                    .font(Theme.body(.subheadline).weight(.bold))
                    .foregroundStyle(Theme.ink)
                // Owned tiles keep the line's height, so a row stays even.
                ZStack {
                    CoinLabel(amount: 0).hidden()
                    if let price { CoinLabel(amount: price) }
                }
                .font(Theme.body(.subheadline).weight(.bold))
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 104)
            .background(trying ? Theme.lime : .white, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if worn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Theme.plum, in: Circle())
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityIdentifier(identifier)
        .accessibilityValue(worn ? "Wearing" : trying ? "Trying on" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityAction(named: actionName, tap)
    }

    private var identifier: String {
        if case .coat = item { return "shop-coat-\(item.id)" }
        return "shop-item-\(item.id)"
    }

    private var actionName: Text {
        if case .coat = item { return Text("Try on") }
        return Text(on ? "Take off" : "Try on")
    }
}

/// A tile lifted off the tray and following the finger.
struct ShopDrag: Equatable {
    var item: ShopItem
    /// The middle of the tile it came from, where it springs back to.
    var origin: CGPoint
    var finger: CGPoint
    var returning = false
    var serial: Int

    /// Held a little above the finger, so the thumb doesn't hide it.
    var center: CGPoint { returning ? origin : CGPoint(x: finger.x, y: finger.y - 44) }
}

/// Where the stage and tiles are. A class, so scrolling doesn't redraw the shop.
@MainActor
final class ShopFrames {
    /// The shop's corner in the window.
    var origin = CGPoint.zero
    var stage = CGRect.zero
    var tiles: [ShopItem: CGRect] = [:]

    func local(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - origin.x, y: point.y - origin.y) }
}

extension View {
    /// Hands over this view's frame in `space` as it moves.
    func readFrame(in space: CoordinateSpace, _ read: @escaping (CGRect) -> Void) -> some View {
        background {
            GeometryReader { geo in
                Color.clear
                    .onChange(of: geo.frame(in: space), initial: true) { _, frame in read(frame) }
            }
        }
    }
}
