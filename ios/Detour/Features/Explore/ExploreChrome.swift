import SwiftUI

struct ExploreCategoryChip: View {
    var title: String
    var symbol: String?
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(Theme.body(.caption).weight(.semibold))
                }
                Text(title)
                    .font(Theme.body(.subheadline).weight(.semibold))
            }
            .foregroundStyle(selected ? Theme.plum : Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: Theme.target)
            .background(selected ? Theme.lime : .white)
            .clipShape(Capsule())
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityLabel(title)
    }
}

struct ExploreLimePin: View {
    var selected: Bool

    var body: some View {
        ZStack {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: selected ? 34 : 28, weight: .bold))
                .foregroundStyle(selected ? Theme.lime : Theme.berry)
                .background(Circle().fill(Theme.ink).padding(-2))
            Circle()
                .fill(selected ? Theme.ink : Theme.canvas)
                .frame(width: selected ? 10 : 8, height: selected ? 10 : 8)
                .offset(y: selected ? -4 : -3)
        }
        .frame(width: Theme.target, height: Theme.target)
        .accessibilityHidden(true)
    }
}

struct ExploreOriginPin: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.plum)
                .frame(width: 18, height: 18)
            Circle()
                .stroke(Theme.lime, lineWidth: 3)
                .frame(width: 18, height: 18)
        }
        .frame(width: Theme.target, height: Theme.target)
        .accessibilityLabel("Chosen starting place")
    }
}

enum ExploreChrome {
    static func symbol(for category: String) -> String {
        switch category {
        case "food": return "fork.knife"
        case "outdoors": return "leaf"
        case "culture": return "building.columns"
        case "creative": return "paintpalette"
        case "social": return "person.2"
        case "sports": return "figure.run"
        default: return "sparkles"
        }
    }
}
