import MatrixCore
import PhotosUI
import SwiftUI

struct GroupEditor: View {
    let account: MatrixAccount
    let info: ChatInfo
    var changed: (ChatInfo) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String?
    @State private var selection: PhotosPickerItem?
    @State private var picture: AttachmentDraft?
    @State private var loading = false
    @State private var saving = false
    @State private var savedName: String?
    @State private var problem: String?

    var body: some View {
        let current = savedName ?? info.roomName
        let proposed = (name ?? current).trimmingCharacters(in: .whitespacesAndNewlines)
        let renamed = info.canRename && !proposed.isEmpty && proposed != current
        Form {
            Section {
                if info.canRename {
                    TextField("Group name", text: Binding(get: { name ?? current }, set: { name = $0 }))
                }
                if info.canChangePicture {
                    if let picture, let thumb = picture.attachment.thumbnail,
                       let image = UIImage(contentsOfFile: thumb.file.path) {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: 110, height: 110).clipShape(Circle())
                            .frame(maxWidth: .infinity).accessibilityLabel("New group photo")
                    }
                    PhotosPicker(selection: $selection, matching: .images) {
                        Label("Choose group photo", systemImage: "photo")
                    }
                    if picture != nil { Button("Discard new photo") { clearSelection() } }
                }
            } footer: {
                Text("Everyone in this group will see the new name or photo. Your personal name stays the same.")
            }
            if let problem { Text(problem).foregroundStyle(.red) }
            if loading || saving { ProgressView(saving ? "Saving…" : "Preparing photo…") }
        }
        .navigationTitle("Edit group").navigationBarTitleDisplayMode(.inline)
        .disabled(loading || saving)
        .interactiveDismissDisabled(saving)
        .navigationBarBackButtonHidden(saving)
        .toolbar {
            Button("Save") { save(renamed ? proposed : nil) }
                .disabled(loading || saving || (!renamed && picture == nil) || (name != nil && proposed.isEmpty))
        }
        .task(id: selection) {
            guard let selection else { return }
            loading = true
            defer { loading = false }
            do {
                guard let new = try await selection.loadTransferable(type: AttachmentDraft.self) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                guard !Task.isCancelled else { new.remove(); return }
                picture?.remove()
                picture = new
                problem = nil
            } catch { if !Task.isCancelled { problem = "Couldn’t load this photo. Choose another one." } }
        }
        .onDisappear { if !saving { clearSelection() } }
    }

    private func clearSelection() {
        picture?.remove()
        picture = nil
        selection = nil
    }

    private func save(_ next: String?) {
        guard !saving else { return }
        saving = true
        problem = nil
        Task {
            defer { saving = false }
            do {
                if let next {
                    try await account.setRoomName(roomId: info.id, name: next)
                    savedName = next
                    var renamed = info
                    renamed.roomName = next
                    if renamed.customName.isEmpty { renamed.name = next }
                    changed(renamed)
                }
                if let picture {
                    guard let thumb = picture.attachment.thumbnail else { throw CocoaError(.fileReadCorruptFile) }
                    try await account.setRoomPicture(roomId: info.id, file: thumb.file, mimetype: thumb.mimetype,
                                                     width: thumb.width, height: thumb.height)
                    clearSelection()
                    if let updated = try? await account.chatInfo(roomId: info.id) { changed(updated) }
                }
                dismiss()
            } catch {
                problem = savedName != nil ? "The name is saved. Try saving the photo again." : "Couldn’t update the group. Try again."
            }
        }
    }
}
