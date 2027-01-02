import SwiftUI
import UIKit

struct RecapView: View {
    @Environment(AppModel.self) private var app

    @State private var recap: RecapSummary?
    @State private var memories: [Memory] = []
    @State private var loadError: String?
    /// Starts the numbers rolling up from zero.
    @State private var counted = false
    @State private var loadedUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if recap == nil && loadError == nil {
                    SkeletonCard(height: 120)
                    SkeletonRows(count: 2)
                } else if let loadError, recap == nil {
                    StatusPanel(
                        title: "Recap is unavailable",
                        message: loadError,
                        retry: { Task { await load() } }
                    )
                } else if let recap {
                    recapBody(recap)
                }
            }
            .padding(16)
        }
        .journalScreen()
        .navigationTitle("Recap")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(app.userId)-\(app.revision)") {
            await load()
        }
        .onChange(of: app.userId) {
            JournalThumbnails.clear()
        }
        .refreshable {
            await load()
        }
    }

    @ViewBuilder
    private func recapBody(_ recap: RecapSummary) -> some View {
        Text(PersonalFormatting.monthTitle(recap.month))
            .font(Theme.title(.largeTitle))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
            .entrance()

        if let loadError {
            StatusPanel(
                title: "Showing the last loaded recap",
                message: loadError,
                retryTitle: "Refresh",
                retry: { Task { await load() } }
            )
        }

        HStack(spacing: 12) {
            stat("Memories", recap.count, fill: Theme.sun)
            stat("XP", recap.xp, fill: Theme.pink)
        }
        .entrance(1)
        .onAppear { counted = true }

        HStack(spacing: 12) {
            if let category = recap.topCategory {
                CategoryArt(category: category)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Top category")
                    .font(Theme.body(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                Text(recap.topCategory.map(PersonalFormatting.category) ?? "None yet")
                    .font(Theme.title(.title2))
                    .foregroundStyle(Theme.ink)
            }
        }
        .paperCard()
        .accessibilityElement(children: .combine)
        .entrance(2)

        let monthMemories = PersonalLogic.memories(inMonth: recap.month, from: memories)
        let photos = monthMemories.filter { JournalPhotos.hasPhoto(userId: app.userId, memoryId: $0.id) }

        if recap.count == 0 {
            HungPicture(category: "", image: nil, height: 190, tilt: -1) { EmptyView() }
                .entrance(3)

            StatusPanel(title: "A quiet month so far", retryTitle: nil)
                .entrance(4)
        }

        if !photos.isEmpty {
            Text("Photos from this month")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
                .entrance(3)
            Text("Photos stay on this device.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)
                .entrance(3)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, memory in
                    RecapPhoto(userId: app.userId, memory: memory)
                        .entrance(3 + index)
                }
            }
        } else if recap.count > 0 {
            Text("No private photos are stored on this device for this month.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)
                .entrance(3)
        }

        if !monthMemories.isEmpty {
            Text("This month's journal")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
                .entrance(4)
            ForEach(Array(monthMemories.enumerated()), id: \.element.id) { index, memory in
                NavigationLink(value: PersonalRoute.memory(memory)) {
                    HStack(spacing: 12) {
                        CategoryArt(category: memory.category)
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(memory.title)
                                .font(Theme.title(.title3))
                                .foregroundStyle(Theme.ink)
                            Text("\(memory.place) · \(PersonalFormatting.day(memory.completedAt))")
                                .font(Theme.body(.subheadline))
                                .foregroundStyle(Theme.inkSoft)
                        }
                        Spacer()
                    }
                    .paperCard(padding: 12)
                }
                .buttonStyle(SquishButtonStyle())
                .entrance(4 + index)
            }
        }
    }

    private func stat(_ label: String, _ value: Int, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(Theme.body(.subheadline).weight(.bold))
                .foregroundStyle(Theme.plum)
            CountingText(value: counted ? value : 0)
                .font(Theme.title(.largeTitle))
                .foregroundStyle(Theme.ink)
        }
        .paperCard(fill)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    private struct RecapPhoto: View {
        var userId: String
        var memory: Memory

        @State private var image: UIImage?

        var body: some View {
            Color.white
                .frame(height: 140)
                .overlay {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .animation(.easeOut(duration: 0.25), value: image != nil)
                .task(id: "\(userId)/\(memory.id)") {
                    image = await JournalThumbnails.load(userId: userId, memoryId: memory.id, maxPixel: 600)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel("Private photo for \(memory.title)")
        }
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            recap = nil
            memories = []
            loadError = nil
            counted = false
            loadedUserId = userId
        }
        do {
            async let recapTask = PersonalAPI.recap(app.api)
            async let journalTask = PersonalAPI.memories(app.api)
            let nextRecap = try await recapTask
            let journal = try await journalTask
            guard userId == app.userId else { return }
            recap = nextRecap
            memories = journal.memories
            loadError = nil
        } catch {
            guard userId == app.userId else { return }
            loadError = PersonalFailure.message(for: error)
        }
    }
}
