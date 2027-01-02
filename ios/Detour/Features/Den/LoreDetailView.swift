import SwiftUI

struct LoreDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State var lore: Lore
    let author: Member?
    let photos: DenPhotoCache
    var onChange: (Den) -> Void
    var onBlocked: () -> Void

    @State private var working = false
    @State private var errorMessage: String?
    @State private var confirmRemove = false
    @State private var safetyMember: Member?

    private var isMine: Bool { lore.userId == app.userId }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    polaroid
                    Text(DenLogic.voteLine(lore, userId: app.userId))
                        .font(DenPalette.body())
                        .multilineTextAlignment(.center)
                    if let errorMessage {
                        Text(errorMessage).font(DenPalette.body()).cartoonCard(.white)
                    }
                    if !isMine && !lore.canon && !lore.voted {
                        Button(working ? "Counting votes…" : "Canon!") {
                            Task { await run { try await DenAPI.voteCanon(api: app.api, loreId: lore.id) } }
                        }
                        .buttonStyle(CartoonButtonStyle())
                        .accessibilityIdentifier("vote-canon")
                    }
                    if lore.canRemove {
                        Button("Take it down") { confirmRemove = true }
                            .buttonStyle(CartoonButtonStyle(fill: .white))
                    }
                    if !isMine, let author {
                        Button { safetyMember = author } label: {
                            Text("Report or block \(author.handle)")
                                .underline()
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .font(DenPalette.body(.subheadline))
                    }
                }
                .disabled(working)
                .padding(20)
            }
            .foregroundStyle(DenPalette.ink)
            .background(DenPalette.sun.ignoresSafeArea())
            .navigationTitle("\(lore.handle)'s lore")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.tint(DenPalette.ink)
                }
            }
        }
        .confirmationDialog("Take this down?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Take it down", role: .destructive) {
                Task {
                    await run { try await DenAPI.remove(api: app.api, loreId: lore.id) }
                }
            }
            Button("Leave it up", role: .cancel) {}
        } message: {
            Text("The photo and its votes are deleted from the den. The den keeps its energy.")
        }
        .sheet(item: $safetyMember) { member in
            CrewSafetySheet(member: member, onBlocked: onBlocked)
        }
    }

    private var polaroid: some View {
        VStack(alignment: .leading, spacing: 8) {
            LorePhotoView(loreId: lore.id, photos: photos)
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                // Combined, so a failed photo can still be retried.
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Photo for \(lore.caption)")
            Text(lore.caption)
                .font(DenPalette.title(.title2))
                .fixedSize(horizontal: false, vertical: true)
            Text("Quest: \(lore.title)").font(DenPalette.body(.subheadline))
        }
        .cartoonCard(.white, radius: 12)
        .overlay(alignment: .topTrailing) {
            if lore.canon {
                Text("CANON")
                    .font(DenPalette.title(.title))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DenPalette.stamp, in: RoundedRectangle(cornerRadius: 14))
                    .rotationEffect(.degrees(12))
                    .offset(x: 6, y: 18)
                    .transition(reduceMotion ? .opacity : .scale(scale: 2).combined(with: .opacity))
            }
        }
        .rotationEffect(.degrees(1.5))
    }

    @MainActor
    private func run(_ action: () async throws -> Den) async {
        working = true
        errorMessage = nil
        defer { working = false }
        do {
            let den = try await action()
            onChange(den)
            guard let updated = den.lore.first(where: { $0.id == lore.id }) else {
                Haptics.success()
                dismiss()
                return
            }
            let stamped = updated.canon && !lore.canon
            withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.4, bounce: 0.4)) { lore = updated }
            if stamped {
                // The thud lands with the stamp.
                try? await Task.sleep(for: .milliseconds(180))
                Haptics.thud()
            } else {
                Haptics.success()
            }
        } catch {
            let failure = CrewFailure.from(error)
            Haptics.failure()
            errorMessage = failure == .notFound ? "This lore was already taken down." : failure.message
        }
    }
}
