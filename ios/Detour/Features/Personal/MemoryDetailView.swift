import PhotosUI
import SwiftUI

struct MemoryDetailView: View {
    @Environment(AppModel.self) private var app

    var memory: Memory

    @State private var pickerItem: PhotosPickerItem?
    @State private var preview: UIImage?
    /// Known at once, so the buttons don't change while the picture decodes.
    @State private var hasPhoto = false
    @State private var photoError: String?
    @State private var savingPhoto = false
    @State private var pendingData: Data?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(memory.title)
                    .font(Theme.title(.largeTitle))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                HungPicture(category: memory.category, image: preview, height: 260, tilt: -1.2) { EmptyView() }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(hasPhoto ? "Private photo for \(memory.title)" : "Category drawing for \(memory.title)")
                .animation(.easeOut(duration: 0.25), value: preview != nil)

                VStack(alignment: .leading, spacing: 12) {
                    fact("Place", memory.place)
                    Hairline()
                    fact("Completed", "\(PersonalFormatting.day(memory.completedAt)) · \(PersonalFormatting.clock(memory.completedAt))")
                    Hairline()
                    fact("XP", memory.xpAwarded > 0 ? PersonalFormatting.xp(memory.xpAwarded) : "No new XP")
                    Hairline()
                    fact("Method", memory.method == "self" ? "Self-confirm" : memory.method)
                }
                .paperCard()

                HangInDenSection(memory: memory, photo: preview)

                photoSection
            }
            .padding(16)
        }
        .journalScreen()
        .navigationTitle("Memory")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: app.userId) {
            await reloadPhoto()
        }
        .onChange(of: app.userId) { _, _ in
            JournalThumbnails.clear()
            preview = nil
            hasPhoto = false
            pendingData = nil
            photoError = nil
        }
        .onChange(of: pickerItem) { _, item in
            Task { await importPhoto(item) }
        }
    }

    @ViewBuilder
    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Private photo")
                    .font(Theme.title(.title3))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if hasPhoto {
                    Menu {
                        Button("Remove photo", systemImage: "trash", role: .destructive) {
                            removePhoto()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.ink)
                            .frame(width: Theme.target, height: Theme.target)
                            .background(.white, in: Circle())
                    }
                    .disabled(savingPhoto)
                    .accessibilityLabel("Photo options")
                }
            }
            Text("Stored only for this account on this device unless you hang it in a den. Replacing or removing it here does not change a photo already in a den.")
                .font(Theme.body(.footnote))
                .foregroundStyle(Theme.inkSoft)

            PhotosPicker(selection: $pickerItem, matching: .images) {
                HStack(spacing: 8) {
                    if savingPhoto {
                        ProgressView()
                            .tint(Theme.ink)
                            .accessibilityLabel("Saving photo on this device")
                    }
                    Text(hasPhoto ? "Replace photo" : "Add a private photo")
                }
                .buttonFace()
            }
            .allowsHitTesting(!savingPhoto)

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

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(Theme.body(.subheadline))
                .foregroundStyle(Theme.inkSoft)
            Spacer()
            Text(value)
                .font(Theme.body(.body).weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private func reloadPhoto() async {
        let userId = app.userId
        hasPhoto = JournalPhotos.hasPhoto(userId: userId, memoryId: memory.id)
        let image = await JournalThumbnails.load(userId: userId, memoryId: memory.id, maxPixel: JournalPhotos.maxLongEdge)
        guard userId == app.userId else { return }
        preview = image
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
            await reloadPhoto()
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
            await reloadPhoto()
            pendingData = nil
        } catch {
            photoError = error.localizedDescription
        }
    }

    private func removePhoto() {
        do {
            try JournalPhotos.remove(userId: app.userId, memoryId: memory.id)
            preview = nil
            hasPhoto = false
            pendingData = nil
            photoError = nil
        } catch {
            photoError = error.localizedDescription
        }
    }
}
