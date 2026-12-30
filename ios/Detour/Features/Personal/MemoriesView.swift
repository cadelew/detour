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
                .foregroundStyle(Theme.forest)
                .accessibilityAddTraits(.isHeader)
            HighlighterHeadline(leading: "Your season", highlight: "so far.")
            Text("Completed quests stay on your account. Photos stay on this device.")
                .font(.body)
                .foregroundStyle(Theme.ink.opacity(0.78))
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
                    .font(.headline)
                    .foregroundStyle(Theme.forest)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.lime)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Create recap")
                .accessibilityHint("Opens this month's recap")
            }
        }
    }

    private func seasonStats(_ recap: RecapSummary) -> some View {
        HStack(spacing: 16) {
            stat(icon: "bolt.fill", value: "\(recap.count)", label: recap.count == 1 ? "quest completed" : "quests completed")
            stat(icon: "sparkles", value: "\(recap.xp)", label: "XP this UTC month")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(recap.count) quests completed, \(recap.xp) XP this UTC month")
    }

    private func stat(icon: String, value: String, label: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Theme.forest)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(Theme.ink)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.ink.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .bottomLeading) {
                Image("DetourHero")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipped()
                PhotoScrim()
                Text("No memories yet")
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(.white)
                    .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))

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
        return VStack(alignment: .leading, spacing: 10) {
            mosaicLayout(Array(tiles))
            if memories.count > 8 {
                ForEach(Array(memories.dropFirst(8))) { memory in
                    NavigationLink(value: PersonalRoute.memory(memory)) {
                        CompactMemoryRow(memory: memory, image: JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id))
                    }
                    .buttonStyle(.plain)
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
            HStack(alignment: .top, spacing: 10) {
                mosaicLink(tiles[0], height: 280)
                VStack(spacing: 10) {
                    mosaicLink(tiles[1], height: 135)
                    if tiles.count > 2 {
                        mosaicLink(tiles[2], height: 135)
                    }
                }
            }
            if tiles.count > 3 {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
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
        .buttonStyle(.plain)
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
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(Theme.photoName(for: memory.category))
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: 64, height: 64)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(memory.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(PersonalFormatting.category(memory.category)) · \(PersonalFormatting.day(memory.completedAt))")
                    .font(.caption)
                    .foregroundStyle(Theme.ink.opacity(0.7))
            }
            Spacer()
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(memory.title), \(memory.place)")
        .accessibilityHint("Opens this memory")
    }
}
