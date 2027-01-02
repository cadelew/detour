import PhotosUI
import SwiftUI

struct CompletionView: View {
    @Environment(AppModel.self) private var app

    var memory: Memory
    var totalXP: Int
    var coins = 0
    var streak: StreakGain? = nil

    @State private var pickerItem: PhotosPickerItem?
    @State private var preview: UIImage?
    @State private var photoError: String?
    @State private var savingPhoto = false
    @State private var pendingData: Data?
    @State private var boundUserId: String?
    @State private var party = 0
    @State private var shownXP = 0
    @State private var shownStreak: Int?
    @State private var flamePopped = false
    @State private var milestoneParty = 0
    @State private var sound = DenSound()
    @State private var showPaywall = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(memory.title)
                        .font(Theme.title(.largeTitle))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(memory.place) · \(PersonalFormatting.day(memory.completedAt))")
                        .font(Theme.body())
                        .foregroundStyle(Theme.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)

                PokeableAlien(companion: app.companion, height: 150, cheering: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .background { ConfettiBurst(trigger: party).frame(width: 600, height: 600) }

                if let streak, streak.extended {
                    StreakCelebrationCard(
                        gain: streak,
                        today: StreakLogic.localDay(),
                        days: app.stats.streak?.days ?? [],
                        shownCount: shownStreak ?? max(0, streak.current - 1),
                        popped: flamePopped,
                        coinParty: milestoneParty
                    )
                    .zIndex(1)
                }

                HungPicture(category: memory.category, image: preview, height: 240, tilt: -1.2) {
                    Text(memory.title)
                        .font(Theme.title(.title3))
                        .foregroundStyle(Theme.ink)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(memory.xpAwarded > 0 ? PersonalFormatting.plusXP(shownXP) : "No new XP")
                        .contentTransition(.numericText())
                        .accessibilityLabel(memory.xpAwarded > 0 ? PersonalFormatting.plusXP(memory.xpAwarded) : "No new XP")
                        .font(Theme.title(.title))
                        .foregroundStyle(Theme.plum)
                    if coins > 0 {
                        CoinLabel(amount: coins, prefix: "+")
                            .font(Theme.title(.title2))
                    }
                    Text("\(totalXP) XP in total")
                        .font(.body)
                        .foregroundStyle(Theme.inkSoft)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))

                HangInDenSection(memory: memory, photo: preview)

                photoSection

                NavigationLink(value: PersonalRoute.memory(memory)) {
                    Text("Open in Memories")
                        .buttonFace(.white)
                }
                .buttonStyle(SquishButtonStyle())
            }
            .padding(16)
        }
        .journalScreen()
        .task {
            await celebrate()
            await offerPro()
        }
        .task {
            await app.stats.refresh(app.api)
            await StreakReminder.shared.sync(doneToday: true, alienName: app.companion?.displayName ?? "Your alien")
        }
        .fullScreenCover(isPresented: $showPaywall) {
            DetourPaywall(startsWelcomeDeal: true)
        }
        .navigationTitle("Complete")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if boundUserId != app.userId {
                preview = nil
                photoError = nil
                pendingData = nil
                boundUserId = app.userId
            }
            preview = JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id)
        }
        .onChange(of: pickerItem) { _, item in
            Task { await importPhoto(item) }
        }
    }

    /// The payoff for going outside: confetti, a fanfare, and the XP counting up under your thumb.
    private func celebrate() async {
        guard party == 0 else { return }
        party = 1
        try? await Task.sleep(for: .seconds(0.3))
        Haptics.success()
        sound.fanfare()
        let steps = reduceMotion ? 1 : 10
        for step in 1...steps where memory.xpAwarded > 0 {
            withAnimation { shownXP = memory.xpAwarded * step / steps }
            sound.tick(step - 1)
            try? await Task.sleep(for: .seconds(0.07))
        }
        shownXP = memory.xpAwarded
        await celebrateStreak()
    }

    /// After the XP: the flame lands, the day count rolls over, and a milestone gets its own burst.
    private func celebrateStreak() async {
        guard let streak, streak.extended else { return }
        try? await Task.sleep(for: .seconds(0.25))
        withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.6)) { flamePopped = true }
        Haptics.thud()
        try? await Task.sleep(for: .seconds(0.35))
        withAnimation(reduceMotion ? nil : .snappy) { shownStreak = streak.current }
        Haptics.success()
        guard streak.milestoneCoins > 0 else { return }
        try? await Task.sleep(for: .seconds(0.5))
        milestoneParty = 1
        sound.fanfare()
    }

    /// Offers Pro once per account, at the high point right after a detour. Never again on its own.
    private func offerPro() async {
        guard PaywallStore.isOpen, !WelcomeDeal().hasStarted(userID: app.userId) else { return }
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        // Don't cover a photo someone is in the middle of adding.
        guard pickerItem == nil else { return }
        showPaywall = true
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Private photo")
                .font(Theme.title(.title3))
                .foregroundStyle(Theme.ink)
            Text("Stays on this phone unless you hang it in a den.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)

            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .accessibilityLabel("Private photo for \(memory.title)")
            }

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Text(preview == nil ? "Add a private photo" : "Replace photo")
                    .buttonFace()
            }
            .disabled(savingPhoto)
            .accessibilityLabel(preview == nil ? "Add a private photo" : "Replace photo")

            if preview != nil {
                QuietButton(title: "Remove photo") {
                    removePhoto()
                }
            }

            if savingPhoto {
                Text("Saving…")
                    .font(.footnote)
                    .foregroundStyle(Theme.plum)
            }

            if let photoError {
                ErrorText(message: photoError)
                if pendingData != nil {
                    QuietButton(title: "Retry photo save") {
                        Task { await persist(pendingData) }
                    }
                }
            }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        savingPhoto = true
        photoError = nil
        defer { savingPhoto = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw JournalPhotoError.unreadable
            }
            pendingData = data
            try JournalPhotos.save(userId: app.userId, memoryId: memory.id, imageData: data)
            preview = JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id)
            pendingData = nil
        } catch {
            photoError = error.localizedDescription
        }
    }

    private func persist(_ data: Data?) async {
        guard let data else { return }
        savingPhoto = true
        photoError = nil
        defer { savingPhoto = false }
        do {
            try JournalPhotos.save(userId: app.userId, memoryId: memory.id, imageData: data)
            preview = JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id)
            pendingData = nil
        } catch {
            photoError = error.localizedDescription
        }
    }

    private func removePhoto() {
        do {
            try JournalPhotos.remove(userId: app.userId, memoryId: memory.id)
            preview = nil
            pendingData = nil
            photoError = nil
        } catch {
            photoError = error.localizedDescription
        }
    }
}
