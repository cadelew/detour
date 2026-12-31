import SwiftUI

/// Crewmates whose aliens are about to be introduced.
struct CrewLanding: Identifiable {
    let id = UUID()
    let strangers: [Member]
}

/// Another ship lands, and a friend's real alien runs out to meet yours.
/// When there are several, they share a ship and come out one at a time.
struct AlienDiscoveryView: View {
    let strangers: [Member]
    let companion: Companion?
    var onMeet: ([String]) -> Void
    var onDone: () -> Void

    @State private var index = 0
    @State private var arrived = false

    var body: some View {
        let member = strangers[index]
        let isLast = index == strangers.count - 1
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                Button("Skip") {
                    onMeet(strangers.map(\.id))
                    onDone()
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.plum)
                .frame(minWidth: Theme.target, minHeight: Theme.target)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .opacity(arrived && isLast ? 0 : 1)
                .disabled(arrived && isLast)
                .accessibilityHidden(arrived && isLast)

                Text(title(member))
                    .font(Theme.title(.largeTitle))
                    .foregroundStyle(Theme.plum)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(arrived ? "\(member.handle) is showing it around Earth." : "You're not the only guide on Earth.")
                    .font(Theme.body())
                    .foregroundStyle(Theme.inkSoft)

                if let alien = member.alien {
                    StoryLanding(companion: alien, arrived: $arrived, active: true, parked: index > 0, greeter: companion)
                        .id(member.id)
                }
            }
            .padding(Theme.margin)
        }
        .safeAreaInset(edge: .bottom) {
            if arrived {
                Button(isLast ? "Show them Earth together" : "Someone else is in there") {
                    if isLast {
                        onDone()
                    } else {
                        arrived = false
                        index += 1
                    }
                }
                .buttonStyle(CartoonButtonStyle())
                .accessibilityIdentifier("discovery-next")
                .padding(Theme.margin)
            }
        }
        .background(Theme.lavender.ignoresSafeArea())
        .onChange(of: arrived) { _, now in
            if now { onMeet([member.id]) }
        }
        .accessibilityIdentifier("alien-discovery")
    }

    private func title(_ member: Member) -> String {
        if arrived { return "It's \(member.alien?.displayName ?? "an alien")!" }
        return index == 0 ? "Another ship is landing." : "There's more of them."
    }
}
