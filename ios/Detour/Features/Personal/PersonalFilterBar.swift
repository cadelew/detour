import SwiftUI

struct PersonalFilterBar: View {
    @Environment(AppModel.self) private var app

    var showCategory: Bool
    var category: String?
    var onCategory: ((String?) -> Void)?
    var saving: Bool
    var error: String?
    var onChange: (Profile) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            filterGroup(title: "Time") {
                ForEach(PersonalLogic.windows, id: \.self) { minutes in
                    JournalChip(
                        title: "\(minutes) min",
                        selected: app.profile.minutes == minutes
                    ) {
                        Task { await update { $0.minutes = minutes } }
                    }
                    .disabled(saving)
                }
            }

            filterGroup(title: "Budget") {
                ForEach(PersonalLogic.budgetChoices(including: app.profile.budgetCents), id: \.self) { cents in
                    JournalChip(
                        title: PersonalFormatting.cost(cents),
                        selected: app.profile.budgetCents == cents
                    ) {
                        Task { await update { $0.budgetCents = cents } }
                    }
                    .disabled(saving)
                }
            }

            if showCategory {
                filterGroup(title: "Category") {
                    JournalChip(title: "All", selected: category == nil) {
                        onCategory?(nil)
                    }
                    ForEach(PersonalLogic.categories, id: \.self) { value in
                        JournalChip(
                            title: PersonalFormatting.category(value),
                            selected: category == value
                        ) {
                            onCategory?(value)
                        }
                    }
                }
            }

            if app.profile.stepFree {
                Text("Showing step-free quests from your profile.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink.opacity(0.72))
            }

            if saving {
                Text("Saving your window…")
                    .font(.footnote)
                    .foregroundStyle(Theme.forest)
            }

            if let error {
                ErrorText(message: error)
            }
        }
    }

    private func filterGroup<Content: View>(title: String, @ViewBuilder chips: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            ChipWrap {
                chips()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func update(_ mutate: (inout Profile) -> Void) async {
        var next = app.profile
        mutate(&next)
        guard next != app.profile else { return }
        await onChange(next)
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
