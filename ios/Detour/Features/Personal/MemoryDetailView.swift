import PhotosUI
import SwiftUI

struct MemoryDetailView: View {
    @Environment(AppModel.self) private var app

    var memory: Memory

    @State private var pickerItem: PhotosPickerItem?
    @State private var preview: UIImage?
    @State private var photoError: String?
    @State private var savingPhoto = false
    @State private var pendingData: Data?
    @State private var boundUserId: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                DetourWordmark()

                JournalMasthead(
                    kicker: PersonalFormatting.category(memory.category),
                    title: memory.title,
                    subtitle: "\(memory.place) · \(PersonalFormatting.day(memory.completedAt))"
                )

                ZStack(alignment: .bottomLeading) {
                    Group {
                        if let preview {
                            Image(uiImage: preview)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(Theme.photoName(for: memory.category))
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 240)
                    .clipped()
                    PhotoScrim()
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
                .accessibilityLabel(preview == nil ? "Category photo for \(memory.title)" : "Private photo for \(memory.title)")

                VStack(alignment: .leading, spacing: 12) {
                    fact("Completed", PersonalFormatting.clock(memory.completedAt))
                    Hairline()
                    fact("XP", memory.xpAwarded > 0 ? PersonalFormatting.xp(memory.xpAwarded) : "No new XP")
                    Hairline()
                    fact("Method", memory.method == "self" ? "Self-confirm" : memory.method)
                }
                .padding(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.forest.opacity(0.16), lineWidth: 1)
                )

                HangInDenSection(memory: memory, photo: preview)

                photoSection
            }
            .padding(16)
        }
        .journalScreen()
        .navigationTitle("Memory")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            reloadPhoto()
        }
        .onChange(of: app.userId) { _, _ in
            preview = nil
            pendingData = nil
            photoError = nil
            reloadPhoto()
        }
        .onChange(of: pickerItem) { _, item in
            Task { await importPhoto(item) }
        }
    }

    @ViewBuilder
    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Private photo")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)
            Text("Stored only for this account on this device unless you hang it in a den. Replacing or removing it here does not change a photo already in a den.")
                .font(.footnote)
                .foregroundStyle(Theme.ink.opacity(0.72))

            if preview == nil {
                Text("No photo attached. The image above is category art, not a saved memory photo.")
                    .font(.body)
                    .foregroundStyle(Theme.ink.opacity(0.7))
            }

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Text(preview == nil ? "Add a private photo" : "Replace photo")
                    .font(.headline)
                    .foregroundStyle(Theme.forest)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.lime)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .disabled(savingPhoto)

            if preview != nil {
                QuietButton(title: "Remove photo") {
                    removePhoto()
                }
            }

            if savingPhoto {
                Text("Saving photo on this device…")
                    .font(.footnote)
                    .foregroundStyle(Theme.forest)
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

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.ink.opacity(0.7))
            Spacer()
            Text(value)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private func reloadPhoto() {
        boundUserId = app.userId
        preview = JournalPhotos.loadImage(userId: app.userId, memoryId: memory.id)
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
