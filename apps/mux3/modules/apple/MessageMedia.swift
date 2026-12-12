import AVKit
import MatrixCore
import QuickLook
import SwiftUI

struct MessageMedia: View {
    let line: ChatLine
    let room: String
    let account: MatrixAccount?
    @State private var picture: UIImage?
    @State private var viewing = false
    @State private var visible = false

    var body: some View {
        Button { viewing = true } label: {
            if line.attachment == .photo {
                Group {
                    if let picture {
                        Image(uiImage: picture).resizable().scaledToFill()
                    } else {
                        Image(systemName: "photo").font(.title).frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.primary.opacity(0.12))
                    }
                }
                .frame(maxWidth: 224).frame(height: 164).clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel("View photo")
            } else {
                Label(line.fileName.isEmpty ? line.attachment?.rawValue ?? "File" : line.fileName, systemImage: symbol)
                    .font(.subheadline.weight(.semibold)).lineLimit(3).frame(minHeight: 32)
            }
        }
        .buttonStyle(.plain)
        .disabled(account == nil && line.localFile == nil)
        .fullScreenCover(isPresented: $viewing) { MediaViewer(line: line, room: room, account: account) }
        .onGeometryChange(for: Bool.self) { frame in
            guard let viewport = frame.bounds(of: .scrollView) else { return true }
            return frame.frame(in: .scrollView).intersects(CGRect(origin: .zero, size: viewport.size).insetBy(dx: 0, dy: -300))
        } action: { visible = $0 }
        .task(id: "\(visible)-\(line.event)-\(account != nil)") {
            guard visible, line.attachment == .photo, picture == nil else {
                if !visible { picture = nil }
                return
            }
            var url = line.localFile
            if let account {
                url = try? await account.imageFile(roomId: room, messageId: line.id, full: false, directory: mediaFolder(account))
            }
            guard !Task.isCancelled, let url else { return }
            picture = await UIImage(contentsOfFile: url.path)?.byPreparingThumbnail(ofSize: CGSize(width: 680, height: 500))
        }
    }

    private var symbol: String {
        switch line.attachment {
        case .audio: return "play.circle.fill"
        case .video: return "play.rectangle.fill"
        default: return "doc.fill"
        }
    }
}

private struct MediaViewer: View {
    let line: ChatLine
    let room: String
    let account: MatrixAccount?
    @State private var file: URL?
    @State private var picture: UIImage?
    @State private var player: AVPlayer?
    @State private var failed = false
    @State private var attempt = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let picture {
                    ZoomPhoto(image: picture, label: line.summary).background(.black)
                } else if let player, line.attachment == .audio {
                    VStack(spacing: 28) {
                        Image(systemName: "waveform").font(.system(size: 54)).foregroundStyle(.tint).accessibilityHidden(true)
                        Text(line.sender).font(.title2.bold())
                        AudioControls(player: player, waveform: line.waveform ?? [])
                    }.padding(26)
                } else if let player {
                    VideoPlayer(player: player)
                } else if let file, QLPreviewController.canPreview(file as NSURL) {
                    DocumentPreview(file: file)
                } else if file != nil {
                    ContentUnavailableView("Preview unavailable", systemImage: "doc",
                        description: Text("Use Share to open the file in another app."))
                } else if failed {
                    ContentUnavailableView {
                        Label("Couldn’t load this attachment", systemImage: "exclamationmark.circle")
                    } actions: {
                        Button("Retry") { attempt += 1 }
                    }
                } else { ProgressView("Loading…") }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(line.fileName.isEmpty ? line.attachment?.rawValue ?? "Attachment" : line.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if let file {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Share")
                    }
                }
            }
        }
        .task(id: attempt) { await load() }
        .onDisappear { player?.pause() }
    }

    private func load() async {
        failed = false
        do {
            let url: URL
            if let local = line.localFile { url = local }
            else if let account {
                url = try await account.mediaFile(roomId: room, messageId: line.id, directory: mediaFolder(account))
            } else { throw CocoaError(.fileNoSuchFile) }
            try Task.checkCancellation()
            switch line.attachment {
            case .photo:
                picture = UIImage(contentsOfFile: url.path)
            case .video, .audio:
                let asset = AVURLAsset(url: url)
                if try await asset.load(.isPlayable), !Task.isCancelled {
                    player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                }
            default: break
            }
            file = url
        } catch { failed = true }
    }
}

private struct ZoomPhoto: UIViewRepresentable {
    let image: UIImage
    let label: String
    func makeUIView(context: Context) -> PhotoScrollView {
        let scroll = PhotoScrollView(frame: .zero)
        scroll.accessibilityLabel = label
        scroll.show(image)
        return scroll
    }
    func updateUIView(_ scroll: PhotoScrollView, context: Context) {}
}

private struct DocumentPreview: UIViewControllerRepresentable {
    let file: URL
    func makeCoordinator() -> Source { Source(file) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
    final class Source: NSObject, QLPreviewControllerDataSource {
        let file: URL
        init(_ file: URL) { self.file = file }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { file as NSURL }
    }
}
