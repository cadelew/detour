import SwiftUI

/// Who you tapped, their profile, and the one thing to do with them next.
struct FriendCard: View {
    let person: Person
    let crews: [Crew]
    var onProfile: () -> Void
    var onRoute: (CrewRoute) -> Void
    var onInvite: () -> Void
    var onChange: () -> Void
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                FriendLabel(person: person, size: 56)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Theme.plum)
                        .frame(width: Theme.target, height: Theme.target)
                        .contentShape(Circle())
                }
                .accessibilityLabel("Close")
            }
            if person.hasProfile {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 8) { buttons }
                    VStack(spacing: 8) { buttons }
                }
            } else {
                action
            }
        }
        .padding(Theme.margin)
        .background(.white, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
    }

    @ViewBuilder
    private var buttons: some View {
        CrewSecondaryButton(title: "View profile", action: onProfile)
            .accessibilityIdentifier("friend-view-profile")
        action
    }

    private var action: some View {
        FriendActionButton(person: person, crews: crews, onRoute: onRoute, onInvite: onInvite, onChange: onChange)
    }
}

/// The next thing to do with someone: plan, visit, invite, add or accept.
struct FriendActionButton: View {
    @Environment(AppModel.self) private var app

    let person: Person
    let crews: [Crew]
    var onRoute: (CrewRoute) -> Void
    var onInvite: () -> Void
    var onChange: () -> Void

    /// Them after your own change, until the parent passes a newer one.
    @State private var changed: Person?
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var current: Person {
        guard let changed, changed.id == person.id else { return person }
        return changed
    }

    var body: some View {
        VStack(spacing: 12) {
            if let errorMessage {
                CrewBanner(text: errorMessage)
            }
            action
        }
        .onChange(of: person) { _, _ in
            changed = nil
            errorMessage = nil
        }
    }

    @ViewBuilder
    private var action: some View {
        switch FriendsLogic.cardAction(for: current, crews: crews, userId: app.userId) {
        case .plan(let hosted):
            crewAction(hosted, title: { _ in "Make a plan" }, several: "Make a plan", route: CrewRoute.compose)
        case .visit(let shared):
            crewAction(shared, title: { "Visit \($0.name)" }, several: "Visit a crew", route: CrewRoute.den)
        case .invite:
            CrewPrimaryButton(title: "Invite to a crew", action: onInvite)
        case .add:
            CrewPrimaryButton(title: "Add friend", enabled: !isWorking) { add() }
        case .accept:
            CrewPrimaryButton(title: "Accept", enabled: !isWorking) { add() }
        case .requested:
            CrewPrimaryButton(title: "Requested", enabled: false) {}
        }
    }

    /// Goes straight there for one crew, and asks which for several.
    @ViewBuilder
    private func crewAction(
        _ fitting: [Crew],
        title: (Crew) -> String,
        several: String,
        route: @escaping (String) -> CrewRoute
    ) -> some View {
        if fitting.count == 1, let crew = fitting.first {
            CrewPrimaryButton(title: title(crew)) { onRoute(route(crew.id)) }
        } else {
            Menu {
                ForEach(fitting) { crew in
                    Button(crew.name) { onRoute(route(crew.id)) }
                }
            } label: {
                Text(several).buttonFace()
            }
        }
    }

    private func add() {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        let target = current
        Task {
            defer { isWorking = false }
            do {
                changed = try await FriendsLogic.apply(.add, to: target, api: app.api)
                onChange()
            } catch {
                errorMessage = FriendsLogic.message(for: error)
            }
        }
    }
}
