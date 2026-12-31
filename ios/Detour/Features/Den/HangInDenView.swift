import PhotosUI
import SwiftUI

/// Shown under a finished quest. Sharing is always a separate, explicit choice.
struct HangInDenSection: View {
    let memory: Memory
    let photo: UIImage?

    @State private var showShare = false
    @State private var hungIn: String?

    var body: some View {
        HStack(spacing: 12) {
            GoblinView(goblin: .sunny).frame(width: 64)
            VStack(alignment: .leading, spacing: 8) {
                Text(hungIn.map { "It's up in \($0)" } ?? "Pics or it didn't happen")
                    .font(DenPalette.title(.title3))
                    .fixedSize(horizontal: false, vertical: true)
                Button(hungIn == nil ? "Hang it in a den" : "Hang it in another den") { showShare = true }
                    .buttonStyle(CartoonButtonStyle())
                    .accessibilityIdentifier("hang-in-den")
            }
        }
        .foregroundStyle(DenPalette.ink)
        .cartoonCard(DenPalette.coral)
        .sheet(isPresented: $showShare) {
            HangInDenSheet(memory: memory, photo: photo) { hungIn = $0 }
        }
    }
}

struct HangInDenSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let memory: Memory
    @State var photo: UIImage?
    var onShared: (String) -> Void

    @State private var crews: [Crew]?
    @State private var crewId = ""
    @State private var caption = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var working = false
    @State private var errorMessage: String?

    private var crew: Crew? { crews?.first { $0.id == crewId } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Pics or it didn't happen")
                        .font(DenPalette.title(.title))
                        .accessibilityAddTraits(.isHeader)
                    photoCard
                    if let errorMessage {
                        Text(errorMessage).font(DenPalette.body()).cartoonCard(.white)
                    }
                    destination
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .foregroundStyle(DenPalette.ink)
            .background(DenPalette.coral.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep it private") { dismiss() }.tint(DenPalette.ink)
                }
            }
        }
        .interactiveDismissDisabled(working)
        .task { await loadCrews() }
        .onChange(of: pickerItem) { _, item in
            Task { await pick(item) }
        }
    }

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                DenPalette.sky
                    .frame(height: 240)
                    .overlay {
                        if let photo {
                            Image(uiImage: photo).resizable().scaledToFill()
                        } else {
                            Label("Choose a photo", systemImage: "photo").font(DenPalette.title(.title3))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(photo == nil ? "Choose a photo" : "Change photo")
            TextField("What happened, in one line", text: $caption, axis: .vertical)
                .font(DenPalette.title(.title3))
                .lineLimit(1...3)
                .frame(minHeight: 44)
                .accessibilityIdentifier("lore-caption")
            Text("\(caption.unicodeScalars.count) of \(DenLogic.captionLimit)")
                .font(DenPalette.body(.footnote))
        }
        .cartoonCard(.white, radius: 12)
    }

    @ViewBuilder
    private var destination: some View {
        if let crews {
            if crews.isEmpty {
                Text("You need a crew first. Start one in the Crew tab, then find this quest in Memories.")
                    .font(DenPalette.body())
                    .cartoonCard(.white)
            } else {
                if crews.count > 1 {
                    HStack {
                        Text("Which den?").font(DenPalette.title(.headline))
                        Spacer()
                        Picker("Which den?", selection: $crewId) {
                            ForEach(crews) { Text($0.name).tag($0.id) }
                        }
                        .tint(DenPalette.ink)
                    }
                    .cartoonCard(.white)
                }
                Button(working ? "Hanging it up…" : "Hang it in \(crew?.name ?? "the den")") {
                    Task { await share() }
                }
                .buttonStyle(CartoonButtonStyle())
                .disabled(working || photo == nil || DenLogic.validatedCaption(caption) == nil)
                .accessibilityIdentifier("share-lore")
                Text("This uploads the photo so \(crew?.name ?? "your crew") can see it, including people who join later. Location data is removed. You can take it down any time.")
                    .font(DenPalette.body(.footnote))
            }
        } else if errorMessage == nil {
            ProgressView("Finding your crews").tint(DenPalette.ink).font(DenPalette.body())
        } else {
            Button("Try again") { Task { await loadCrews() } }.buttonStyle(CartoonButtonStyle())
        }
    }

    @MainActor
    private func loadCrews() async {
        errorMessage = nil
        do {
            let loaded = try await CrewAPI.list(api: app.api).crews
            crews = loaded
            if crew == nil { crewId = loaded.first?.id ?? "" }
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func pick(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        errorMessage = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                throw JournalPhotoError.unreadable
            }
            photo = image
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func share() async {
        guard let crew, let photo, let valid = DenLogic.validatedCaption(caption) else { return }
        working = true
        errorMessage = nil
        defer { working = false }
        do {
            guard let original = photo.jpegData(compressionQuality: 0.95) else { throw JournalPhotoError.encodeFailed }
            let jpeg = try DenLogic.uploadJPEG(from: original)
            let den = try await DenAPI.share(api: app.api, crewId: crew.id, memoryId: memory.id, caption: valid, photo: jpeg)
            guard DenLogic.contains(den, caption: valid, userId: app.userId) else {
                errorMessage = "This memory is already up in \(crew.name). Take the old one down in the den to swap it."
                return
            }
            onShared(crew.name)
            app.invalidate()
            dismiss()
        } catch {
            errorMessage = CrewFailure.from(error).message
        }
    }
}
