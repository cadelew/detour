import PhotosUI
import SwiftUI

struct CompletionView: View {
    @Environment(AppModel.self) private var app

    var memory: Memory
    var totalXP: Int
    var coins = 0
    var streak: StreakGain? = nil
    var newBadges: [Badge] = []
    /// Where Done goes. Without it, Done just leaves this screen.
    var onDone: (() -> Void)? = nil

    @State private var pickerItem: PhotosPickerItem?
    @State private var preview: UIImage?
    @State private var photoError: String?
    @State private var savingPhoto = false
    @State private var pendingData: Data?
    @State private var boundUserId: String?
    @State private var party = 0
    @State private var shownXP = 0
    @State private var shownCoins = 0
    /// Nil until the bar starts to move.
    @State private var barXP: Int?
    @State private var stageShown = false
    @State private var stageParty = 0
    @State private var badgesShown = 0
    @State private var sequence: Task<Void, Never>?
    @State private var announced = false
    @State private var shownStreak: Int?
    @State private var flamePopped = false
    @State private var milestoneParty = 0
    @State private var showPaywall = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.wall) private var wall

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

                VStack(alignment: .leading, spacing: 24) {
                    PokeableAlien(companion: app.companion, height: 150, cheering: true)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                        .background { ConfettiBurst(trigger: party).frame(width: 600, height: 600) }

                    rewardCard

                    if let stageUp { stageCard(stageUp) }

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

                    if !badges.isEmpty { badgeCard }
                }
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { skip() })
                .zIndex(1)

                HungPicture(category: memory.category, image: preview, height: 240, tilt: -1.2) {
                    Text(memory.title)
                        .font(Theme.title(.title3))
                        .foregroundStyle(Theme.ink)
                }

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
        // Inside `journalScreen`, so it sits above the tab bar.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Done") {
                if let onDone { onDone() } else { dismiss() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("completion-done")
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(wall)
        }
        .journalScreen()
        .navigationBarBackButtonHidden(true)
        .task {
            await runRewards()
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

    private var startXP: Int { max(0, totalXP - memory.xpAwarded) }

    /// The stage this quest carried your alien into, if it did.
    private var stageUp: GrowthStage? {
        let stage = GrowthStage.at(xp: totalXP)
        return stage == GrowthStage.at(xp: startXP) ? nil : stage
    }

    private var badges: [Badge] { Array(newBadges.prefix(3)) }

    private var rewardCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Group {
                    if memory.xpAwarded > 0 {
                        CountingText(value: shownXP, prefix: "+", suffix: " XP")
                            .accessibilityLabel(PersonalFormatting.plusXP(memory.xpAwarded))
                    } else {
                        Text("No new XP")
                    }
                }
                .font(Theme.title(.title))
                .foregroundStyle(Theme.plum)
                Spacer(minLength: 0)
                if coins > 0 {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Theme.sun)
                            .overlay(Circle().strokeBorder(Color(denHex: 0xD99A2B), lineWidth: 2))
                            .frame(width: 18, height: 18)
                        CountingText(value: shownCoins, prefix: "+")
                            .font(Theme.title(.title))
                            .foregroundStyle(Theme.ink)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("+\(coins) coins")
                }
            }
            // Tinted, because the bar's track is white.
            StageBar(xp: barXP ?? startXP)
                .padding(12)
                .background(Theme.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .paperCard()
    }

    private func stageCard(_ stage: GrowthStage) -> some View {
        Text(stage.title)
            .font(Theme.title(.largeTitle))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .paperCard(Theme.lime)
            .scaleEffect(stageShown || reduceMotion ? 1 : 0.5)
            .opacity(stageShown ? 1 : 0)
            .overlay { ConfettiBurst(trigger: stageParty).frame(width: 600, height: 600) }
            .accessibilityLabel("New stage, \(stage.title)")
            .accessibilityHidden(!stageShown)
            .zIndex(2)
    }

    private var badgeCard: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(badges.enumerated()), id: \.element.id) { index, badge in
                let shown = index < badgesShown
                VStack(spacing: 8) {
                    BadgeMedal(badge: badge)
                        .frame(width: 72, height: 72)
                    Text(badge.title)
                        .font(Theme.body(.subheadline).weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .scaleEffect(shown || reduceMotion ? 1 : 0.3)
                .opacity(shown ? 1 : 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(badge.title) badge")
                .accessibilityHidden(!shown)
            }
        }
        .paperCard()
        .opacity(badgesShown > 0 ? 1 : 0)
    }

    private func runRewards() async {
        // Back on this screen after leaving it: show where everything ended up.
        guard party == 0 else { return finish() }
        let task = Task { await celebrate() }
        sequence = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        sequence = nil
    }

    /// A tap on the rewards jumps to the end.
    private func skip() {
        guard let running = sequence else { return }
        running.cancel()
        sequence = nil
        finish()
    }

    private func finish() {
        announce()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .snappy) {
            shownXP = memory.xpAwarded
            shownCoins = coins
            barXP = totalXP
            stageShown = true
            flamePopped = true
            shownStreak = streak?.current
            badgesShown = badges.count
        }
    }

    /// One summary for VoiceOver, instead of a string of moments.
    private func announce() {
        guard !announced else { return }
        announced = true
        var parts = [memory.xpAwarded > 0 ? PersonalFormatting.plusXP(memory.xpAwarded) : "No new XP"]
        if coins > 0 { parts.append("+\(coins) coins") }
        if let stageUp { parts.append("New stage, \(stageUp.title)") }
        if let streak, streak.extended {
            parts.append("\(streak.current) day streak")
            if streak.milestoneCoins > 0 { parts.append("+\(streak.milestoneCoins) milestone coins") }
            if streak.freezeEarned { parts.append("+1 freeze") }
        }
        parts += badges.map { "New badge, \($0.title)" }
        AccessibilityNotification.Announcement(parts.joined(separator: ". ")).post()
    }

    /// False once the sequence has been skipped or the screen has gone.
    private func pause(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(for: .seconds(seconds)) } catch { return false }
        return !Task.isCancelled
    }

    private func land(_ change: () -> Void) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.6), change)
    }

    /// The payoff for going outside, one moment at a time: XP and coins, a new stage,
    /// the streak, then badges.
    private func celebrate() async {
        party = 1
        guard await pause(0.3) else { return }
        announce()
        Haptics.success()
        GameSound.shared.fanfare()

        let steps = reduceMotion ? 1 : 6
        if memory.xpAwarded > 0 || coins > 0 {
            for step in 1...steps {
                shownXP = memory.xpAwarded * step / steps
                shownCoins = coins * step / steps
                Haptics.tick()
                GameSound.shared.tick(step - 1)
                guard await pause(0.08) else { return }
            }
            if coins > 0 { GameSound.shared.coin() }
        }

        // A new stage fills the old bar to the brim first, then gets its own moment.
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) {
            barXP = stageUp.map { $0.threshold - 1 } ?? totalXP
        }
        guard await pause(0.7) else { return }
        if stageUp != nil {
            barXP = totalXP
            land { stageShown = true }
            stageParty = 1
            Haptics.thud()
            GameSound.shared.fanfare()
            guard await pause(0.6) else { return }
        }

        if let streak, streak.extended {
            land { flamePopped = true }
            Haptics.thud()
            guard await pause(0.35) else { return }
            withAnimation(reduceMotion ? nil : .snappy) { shownStreak = streak.current }
            Haptics.success()
            if streak.milestoneCoins > 0 {
                guard await pause(0.6) else { return }
                milestoneParty = 1
                Haptics.thud()
                GameSound.shared.fanfare()
                guard await pause(0.5) else { return }
            }
        }

        for index in badges.indices {
            guard await pause(0.35) else { return }
            land { badgesShown = index + 1 }
            Haptics.thud()
            GameSound.shared.equip()
        }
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
