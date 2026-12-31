import PhotosUI
import SwiftUI

struct CompletionView: View {
    @Environment(AppModel.self) private var app

    var memory: Memory
    var totalXP: Int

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
                    kicker: "Memory saved",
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
                    .frame(height: 220)
                    .clipped()
                    PhotoScrim()
                    Text(memory.xpAwarded > 0 ? PersonalFormatting.plusXP(memory.xpAwarded) : "Memory saved")
                        .font(.system(.title2, design: .serif))
                        .foregroundStyle(.white)
                        .padding(16)
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Text(memory.xpAwarded > 0 ? PersonalFormatting.plusXP(memory.xpAwarded) : "No new XP")
                        .font(.system(.title, design: .serif))
                        .foregroundStyle(Theme.forest)
                    Text(memory.xpAwarded > 0
                         ? "This completion added XP. Your total is \(totalXP)."
                         : "This quest already awarded XP today. The memory is still saved. Your total is \(totalXP).")
                        .font(.body)
                        .foregroundStyle(Theme.ink.opacity(0.8))
                    Text("Recorded as a self-confirm. Detour does not claim verified attendance.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink.opacity(0.7))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.lime.opacity(0.28))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                HangInDenSection(memory: memory, photo: preview)

                photoSection

                NavigationLink(value: PersonalRoute.memory(memory)) {
                    Text("Open in Memories")
                        .font(.headline)
                        .foregroundStyle(Theme.forest)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Theme.forest, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .journalScreen()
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

    @ViewBuilder
    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Private photo")
                .font(.system(.title3, design: .serif))
                .foregroundStyle(Theme.ink)
            Text("Optional. The photo stays on this device unless you hang it in a den. Location metadata is always stripped.")
                .font(.footnote)
                .foregroundStyle(Theme.ink.opacity(0.72))

            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityLabel("Private photo for \(memory.title)")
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
            .accessibilityLabel(preview == nil ? "Add a private photo" : "Replace photo")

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
