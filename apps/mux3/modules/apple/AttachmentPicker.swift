import AVFoundation
import MatrixCore
import PhotosUI
import SwiftUI

struct AttachmentPicker: View {
    @ObservedObject var thread: Conversation
    @Binding var pasted: [NSItemProvider]
    @State private var picking = false
    @State private var scheduling = false
    @State private var browsing = false
    @State private var camera = false
    @State private var cameraDenied = false
    @State private var selection: PhotosPickerItem?
    @State private var preparing = false
    @State private var preview: AttachmentDraft?
    @State private var reviewing = false

    var body: some View {
        Menu {
            Button("Photo library", systemImage: "photo.on.rectangle") { picking = true }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take photo", systemImage: "camera") { openCamera() }
            }
            Button("Choose file", systemImage: "folder") { browsing = true }
            if thread.canSchedule && thread.draft.canSend {
                Button("Send later", systemImage: "clock") { scheduling = true }
            }
        } label: {
            Group {
                if preparing { ProgressView() }
                else { Image(systemName: "plus").font(.system(size: 21, weight: .semibold)) }
            }.frame(width: 44, height: 44).background(Color(uiColor: .secondarySystemFill), in: Circle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("Attach")
        .disabled(preparing || thread.sending || thread.editing != nil || thread.messenger.phase == .offline)
        .onChange(of: pasted) { _, providers in
            guard let provider = providers.first else { return }
            pasted = []
            guard providers.count == 1 else {
                thread.notice = "Paste one attachment at a time."
                return
            }
            guard !preparing, !reviewing, !thread.sending, thread.editing == nil,
                  thread.messenger.phase != .offline else { return }
            review { try await AttachmentDraft.pasted(provider) }
        }
        .photosPicker(isPresented: $picking, selection: $selection, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current)
        .onChange(of: selection) { _, item in
            guard let item else { return }
            selection = nil
            prepare { try await item.loadTransferable(type: AttachmentDraft.self) }
        }
        .fileImporter(isPresented: $browsing, allowedContentTypes: [.data]) { result in
            prepare { try AttachmentDraft.document(result.get()) }
        }
        .alert("Camera access is off", isPresented: $cameraDenied) {
            Button("Open Settings") { openMuxSettings() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow camera access to take a photo. You can still choose one from your photo library.")
        }
        .fullScreenCover(isPresented: $camera) {
            PhotoCamera { data in
                camera = false
                if let data { prepare { try AttachmentDraft.photo(data: data) } }
            }.ignoresSafeArea()
        }
        .sheet(isPresented: $scheduling) { SendLaterScreen(thread: thread) }
        .sheet(isPresented: $reviewing, onDismiss: {
            preview?.remove()
            preview = nil
        }) {
            if let item = preview {
                AttachmentPreview(thread: thread, item: item, caption: thread.draft.text) {
                    // a sample message keeps the staged file until the sample session ends.
                    if thread.messenger.isSample { preview = nil }
                    reviewing = false
                }
            }
        }
    }

    private func openCamera() {
        Task {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard thread.messenger.active === thread, UIApplication.shared.applicationState != .background else { return }
            if granted {
                camera = true
            } else if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                cameraDenied = true
            } else {
                thread.notice = "Camera access is restricted on this iPhone."
            }
        }
    }

    private func prepare(_ make: @escaping @Sendable () async throws -> AttachmentDraft?) {
        review { try await Task.detached(priority: .userInitiated, operation: make).value }
    }

    private func review(_ make: @escaping @MainActor () async throws -> AttachmentDraft?) {
        preparing = true
        Task {
            defer { preparing = false }
            do {
                let result = try await make()
                guard let result else { throw CocoaError(.fileReadCorruptFile) }
                guard thread.messenger.active === thread, !thread.sending, thread.editing == nil,
                      thread.messenger.phase != .offline else { result.remove(); return }
                preview = result
                reviewing = true
            } catch {
                thread.notice = "Couldn’t open this attachment. Try selecting it in Files."
            }
        }
    }
}

struct AttachmentPreview: View {
    @ObservedObject var thread: Conversation
    let item: AttachmentDraft
    @State var caption: String
    let sent: () -> Void
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Text("To " + thread.chat.destination).font(.headline).multilineTextAlignment(.center)
                    if item.kind == .photo, let picture = UIImage(contentsOfFile: item.attachment.thumbnail?.file.path ?? "") {
                        Image(uiImage: picture).resizable().scaledToFit().frame(maxHeight: 390)
                            .overlay {
                                if !reduceMotion, item.attachment.mimetype == "image/gif",
                                   let source = AnimatedPhoto.source(item.file) {
                                    GIFSurface(file: source)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 18)).accessibilityLabel("Photo preview")
                    } else {
                        let movie = item.attachment.mimetype.hasPrefix("video/")
                        Image(systemName: movie ? "play.rectangle.fill" : "doc.fill")
                            .font(.system(size: 65)).foregroundStyle(.tint)
                        if movie {
                            Text("Sends as a video file.").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    VStack(spacing: 4) {
                        Text(item.attachment.name).font(.headline)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(item.attachment.size), countStyle: .file))
                            .foregroundStyle(.secondary).font(.subheadline)
                    }
                    TextField("Add a caption", text: $caption, axis: .vertical)
                        .lineLimit(1...8).padding(14)
                        .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 16))
                        .disabled(thread.sending)
                    if failed { Text("Couldn’t send. Check your connection and try again.").foregroundStyle(.red) }
                }.padding()
            }
            .navigationTitle("Send attachment").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(thread.sending) }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            if await thread.send(item, caption: caption) {
                                sent()
                            } else { failed = true }
                        }
                    } label: {
                        if thread.sending { ProgressView() } else { Text("Send") }
                    }.disabled(thread.sending)
                }
            }
        }
        .interactiveDismissDisabled(thread.sending)
    }
}

private struct PhotoCamera: UIViewControllerRepresentable {
    let finish: (Data?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (Data?) -> Void
        init(_ finish: @escaping (Data?) -> Void) { self.finish = finish }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.94))
        }
    }
}
