import SwiftUI

/// The window you last tapped, shown at once and saved one request at a time.
@MainActor
@Observable
final class WindowSaver {
    static let shared = WindowSaver()

    private var pending: Profile?
    private var error: String?
    /// Whose `pending` and `error` these are.
    private var owner = ""
    private var saving = false

    func shown(for app: AppModel) -> Profile {
        owner == app.userId ? pending ?? app.profile : app.profile
    }

    func error(for app: AppModel) -> String? {
        owner == app.userId ? error : nil
    }

    func choose(_ next: Profile, app: AppModel) {
        guard next != shown(for: app) else { return }
        owner = app.userId
        pending = next
        error = nil
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            // Taps during a save replace `pending`, so the last one is the one that sticks.
            while let target = pending, owner == app.userId {
                do {
                    try await app.saveProfile(target)
                } catch {
                    // Only the latest choice failing reverts the chips.
                    guard pending == target else { continue }
                    self.error = PersonalFailure.message(for: error)
                }
                if pending == target { pending = nil }
            }
            pending = nil
        }
    }
}

struct PersonalFilterBar: View {
    @Environment(AppModel.self) private var app

    private var saver: WindowSaver { .shared }

    var body: some View {
        let profile = saver.shown(for: app)
        VStack(alignment: .leading, spacing: 16) {
            filterGroup(title: "Time") {
                ForEach(PersonalLogic.windows, id: \.self) { minutes in
                    ChipButton(title: "\(minutes) min", selected: profile.minutes == minutes) {
                        update { $0.minutes = minutes }
                    }
                }
            }

            filterGroup(title: "Budget") {
                ForEach(PersonalLogic.budgetChoices(including: app.profile.budgetCents), id: \.self) { cents in
                    ChipButton(title: PersonalFormatting.cost(cents), selected: profile.budgetCents == cents) {
                        update { $0.budgetCents = cents }
                    }
                }
            }

            if profile.stepFree {
                Label("Step-free", systemImage: "figure.roll")
                    .font(Theme.body(.footnote).weight(.semibold))
                    .foregroundStyle(Theme.plum)
            }

            if let error = saver.error(for: app) {
                ErrorText(message: error)
            }
        }
    }

    private func filterGroup<Content: View>(title: String, @ViewBuilder chips: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.body(.subheadline).weight(.semibold))
                .foregroundStyle(Theme.ink)
            ChipWrap {
                chips()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func update(_ mutate: (inout Profile) -> Void) {
        var next = saver.shown(for: app)
        mutate(&next)
        saver.choose(next, app: app)
    }
}

private struct ChipWrap: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(in: proposal.width ?? 0, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(in: bounds.width, subviews: subviews).frames
        for (index, frame) in frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(in width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        let limit = width > 0 ? width : .greatestFiniteMagnitude

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > limit {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }

        return (CGSize(width: max(maxX, width), height: y + rowHeight), frames)
    }
}
