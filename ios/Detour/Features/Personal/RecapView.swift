import SwiftUI
import UIKit

struct RecapView: View {
    @Environment(AppModel.self) private var app

    @State private var recap: RecapSummary?
    @State private var memories: [Memory] = []
    @State private var loadError: String?
    @State private var isLoading = false
    @State private var loadedUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if isLoading && recap == nil {
                    LoadingPanel(label: "Gathering this month")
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
        .refreshable {
            await load()
        }
    }

    @ViewBuilder
    private func recapBody(_ recap: RecapSummary) -> some View {
        DetourWordmark()

        JournalMasthead(
            kicker: "UTC month",
            title: PersonalFormatting.utcMonthTitle(recap.month),
            subtitle: "A private count of what you finished. Month boundaries are UTC. Photos stay on this device."
        )

        if let loadError {
            StatusPanel(
                title: "Showing the last loaded recap",
                message: loadError,
                retryTitle: "Refresh",
                retry: { Task { await load() } }
            )
        }

        HStack(spacing: 12) {
            stat("Memories", "\(recap.count)")
            stat("XP", "\(recap.xp)")
        }

        VStack(alignment: .leading, spacing: 8) {
            Text("Top category")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink.opacity(0.7))
            Text(recap.topCategory.map(PersonalFormatting.category) ?? "None yet")
                .font(.system(.title2, design: .serif))
                .foregroundStyle(Theme.ink)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.forest.opacity(0.16), lineWidth: 1)
        )

        let monthMemories = PersonalLogic.memories(inMonth: recap.month, from: memories)
        let photos = monthMemories.compactMap { memory -> RecapPhoto? in
            guard let image = JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id) else {
                return nil
            }
            return RecapPhoto(memory: memory, image: image)
        }

        if recap.count == 0 {
            ZStack(alignment: .bottomLeading) {
                Image("DetourHero")
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipped()
                PhotoScrim()
                Text("A quiet month so far")
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(.white)
                    .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))

            StatusPanel(
                title: "A quiet month so far",
                message: "Finish a quest and this recap will count it. Nothing here is estimated.",
                retryTitle: nil,
                retry: nil
            )
        }

        if !photos.isEmpty {
            Text("Photos from this UTC month")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(photos) { item in
                    Image(uiImage: item.image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 140)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("Private photo for \(item.memory.title)")
                }
            }
        } else if recap.count > 0 {
            Text("No private photos are stored on this device for this UTC month.")
                .font(.footnote)
                .foregroundStyle(Theme.ink.opacity(0.72))
        }

        if !monthMemories.isEmpty {
            Text("This month's journal")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)
            ForEach(monthMemories) { memory in
                NavigationLink(value: PersonalRoute.memory(memory)) {
                    HStack(spacing: 12) {
                        Image(Theme.photoName(for: memory.category))
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(memory.title)
                                .font(.system(.title3, design: .serif))
                                .foregroundStyle(Theme.ink)
                            Text("\(memory.place) · \(PersonalFormatting.day(memory.completedAt))")
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink.opacity(0.75))
                        }
                        Spacer()
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Theme.forest.opacity(0.16), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(Theme.forest)
            Text(value)
                .font(.system(.largeTitle, design: .serif))
                .foregroundStyle(Theme.ink)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.lime.opacity(0.28))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private struct RecapPhoto: Identifiable {
        var memory: Memory
        var image: UIImage
        var id: String { memory.id }
    }

    private func load() async {
        let userId = app.userId
        if loadedUserId != userId {
            recap = nil
            memories = []
            loadError = nil
            loadedUserId = userId
        }
        isLoading = true
        defer { isLoading = false }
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
