import SwiftUI
import UIKit

struct MemoriesView: View {
    @Environment(AppModel.self) private var app

    @State private var memories: [Memory] = []
    @State private var recap: RecapSummary?
    @State private var loadError: String?
    @State private var isLoading = false
    @State private var loadedUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                content
            }
            .padding(16)
        }
        .journalScreen()
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: PersonalRoute.self) { route in
            PersonalDestination(route: route)
        }
        .task(id: "\(app.userId)-\(app.revision)") {
            await load()
        }
        .refreshable {
            await load()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            DetourWordmark()
            Text("Memories")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.plum)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .bottom, spacing: 8) {
                HighlighterHeadline(leading: "Your season", highlight: "so far.")
                Spacer(minLength: 0)
                PokeableAlien(alien: .oneEye, height: 100)
            }
            Text("Completed quests stay on your account. Photos stay on this device.")
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading && memories.isEmpty && recap == nil && loadError == nil {
            LoadingPanel(label: "Opening your journal")
        } else if let loadError, memories.isEmpty, recap == nil {
            StatusPanel(
                title: "Memories are unavailable",
                message: loadError,
                retry: { Task { await load() } }
            )
        } else {
            VStack(alignment: .leading, spacing: 16) {
                if let loadError {
                    StatusPanel(
                        title: "Showing the last loaded journal",
                        message: loadError,
                        retryTitle: "Refresh",
                        retry: { Task { await load() } }
                    )
                }

                if let recap {
                    seasonStats(recap)
                }

                if memories.isEmpty {
                    emptyState
                } else {
                    mosaic
                }

                NavigationLink(value: PersonalRoute.recap) {
                    HStack {
                        Image(systemName: "photo.on.rectangle")
                        Text("Create recap")
                        Spacer()
                        Image(systemName: "arrow.right")
                    }
                    .buttonFace()
                }
                .buttonStyle(SquishButtonStyle())
                .accessibilityLabel("Create recap")
                .accessibilityHint("Opens this month's recap")
            }
        }
    }

    private func seasonStats(_ recap: RecapSummary) -> some View {
        HStack(spacing: 10) {
            stat(icon: "bolt.fill", value: "\(recap.count)", label: recap.count == 1 ? "quest completed" : "quests completed")
            stat(icon: "sparkles", value: "\(recap.xp)", label: "XP this UTC month")
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(recap.count) quests completed, \(recap.xp) XP this UTC month")
    }

    private func stat(icon: String, value: String, label: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Theme.plum)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(Theme.title(.title2))
                    .foregroundStyle(Theme.ink)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .paperCard(padding: 12)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            HungPicture(category: "", image: nil, height: 200, tilt: -1) {
                Text("No memories yet")
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.ink)
            }

            StatusPanel(
                title: "Your journal is empty",
                message: "Accept a quest from Today, do it, then self-confirm. Real memories will appear here. Nothing is invented.",
                retryTitle: nil,
                retry: nil
            )
        }
    }

    private var mosaic: some View {
        let tiles = memories.prefix(8).map { memory in
            MosaicItem(memory: memory, image: JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id))
        }
        return VStack(alignment: .leading, spacing: 14) {
            mosaicLayout(Array(tiles))
            if memories.count > 8 {
                ForEach(Array(memories.dropFirst(8))) { memory in
                    NavigationLink(value: PersonalRoute.memory(memory)) {
                        CompactMemoryRow(memory: memory, image: JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id))
                    }
                    .buttonStyle(SquishButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private func mosaicLayout(_ tiles: [MosaicItem]) -> some View {
        if tiles.count == 1, let first = tiles.first {
            mosaicLink(first, height: 240)
        } else if tiles.count == 2 {
            HStack(spacing: 10) {
                mosaicLink(tiles[0], height: 220)
                mosaicLink(tiles[1], height: 220)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                mosaicLink(tiles[0], height: 304)
                VStack(spacing: 14) {
                    mosaicLink(tiles[1], height: 116)
                    if tiles.count > 2 {
                        mosaicLink(tiles[2], height: 116)
                    }
                }
            }
            if tiles.count > 3 {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(Array(tiles.dropFirst(3))) { item in
                        mosaicLink(item, height: 132)
                    }
                }
            }
        }
    }

    private func mosaicLink(_ item: MosaicItem, height: CGFloat) -> some View {
        NavigationLink(value: PersonalRoute.memory(item.memory)) {
            MemoryMosaicTile(memory: item.memory, image: item.image, height: height)
        }
        .buttonStyle(SquishButtonStyle())
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            memories = []
            recap = nil
            loadError = nil
            loadedUserId = userId
        }
        isLoading = true
        defer { isLoading = false }
        do {
            async let journalTask = PersonalAPI.memories(app.api)
            async let recapTask = PersonalAPI.recap(app.api)
            let journal = try await journalTask
            let nextRecap = try await recapTask
            guard userId == app.userId else { return }
            memories = journal.memories
            recap = nextRecap
            loadError = nil
        } catch {
            guard userId == app.userId else { return }
            loadError = PersonalFailure.message(for: error)
        }
    }
}

private struct MosaicItem: Identifiable {
    var memory: Memory
    var image: UIImage?
    var id: String { memory.id }
}

private struct CompactMemoryRow: View {
    var memory: Memory
    var image: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            MemoryPicture(category: memory.category, image: image)
                .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(memory.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(PersonalFormatting.category(memory.category)) · \(PersonalFormatting.day(memory.completedAt))")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
        }
        .paperCard(padding: 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(memory.title), \(memory.place)")
        .accessibilityHint("Opens this memory")
    }
}
