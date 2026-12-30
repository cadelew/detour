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
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(selected ? Theme.forest : Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: Theme.target)
            .background(selected ? Theme.lime : Color.white.opacity(0.78))
            .overlay(
                Capsule()
                    .stroke(Theme.forest.opacity(selected ? 0 : 0.16), lineWidth: 1)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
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
                .foregroundStyle(Theme.lime)
                .shadow(color: Theme.forest.opacity(0.28), radius: 3, y: 1)
            Circle()
                .fill(Theme.forest)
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
                .fill(Theme.forest)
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
