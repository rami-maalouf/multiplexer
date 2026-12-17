import MatrixCore
import SwiftUI

struct MediaGallery: View {
    @ObservedObject var thread: Conversation
    @State private var media: [ChatLine] = []
    @State private var loading = true
    @State private var failed = false
    @State private var selected: ChatLine?
    @State private var limit = 30
    @State private var more = false
    private var account: MatrixAccount? { thread.messenger.account }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 101), spacing: 3)], spacing: 3) {
                ForEach(media) { item in
                    Button { selected = item } label: {
                        GalleryCell(line: item, room: thread.room, account: account)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel([item.attachment?.rawValue, item.sender, item.date.formatted()]
                        .compactMap { $0 }.joined(separator: ", "))
                }
            }
            if loading { ProgressView().padding() }
            else if failed { InlineWarning(text: "Couldn’t load media.") { Task { await load() } } }
            else if more {
                Button("Show earlier media") { limit += 30 }.padding()
            }
        }
        .overlay {
            if !loading && !failed && media.isEmpty {
                ContentUnavailableView("No photos or videos", systemImage: "photo.on.rectangle")
            }
        }
        .navigationTitle("Photos and videos").navigationBarTitleDisplayMode(.inline)
        .task(id: limit) { await load() }
        .refreshable { if !loading { await load() } }
        .fullScreenCover(item: $selected) { item in
            MediaViewer(line: item, room: thread.room, account: account, fromGallery: true)
        }
    }

    private func load() async {
        loading = true
        failed = false
        defer { loading = false }
        guard let account else {
            media = thread.lines.reversed().filter { $0.attachment == .photo || $0.attachment == .video }
            return
        }
        do {
            let page = try await account.recentMedia(roomId: thread.room, limit: limit + 1)
            guard !Task.isCancelled else { return }
            more = page.count > limit
            media = page.prefix(limit).map { item in
                ChatLine(id: item.id, sender: item.isOwn ? "You" : item.senderName, text: item.caption,
                         date: Date(timeIntervalSince1970: Double(item.timestamp) / 1000), own: item.isOwn,
                         attachment: item.isVideo ? .video : .photo)
            }
        } catch { if !Task.isCancelled { failed = true } }
    }
}

private struct GalleryCell: View {
    let line: ChatLine
    let room: String
    let account: MatrixAccount?
    @State private var image: UIImage?

    var body: some View {
        Color(uiColor: .secondarySystemFill).aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else { Image(systemName: line.attachment == .video ? "film" : "photo").font(.title).foregroundStyle(.secondary) }
            }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if line.attachment == .video {
                    Image(systemName: "play.fill").font(.caption).padding(7).foregroundStyle(.white)
                        .background(.black.opacity(0.6), in: Circle()).padding(6)
                }
            }
            .task(id: line.id) {
                var file = line.localFile
                if let account {
                    if line.attachment == .video {
                        file = try? await account.videoPoster(roomId: room, messageId: line.id, directory: mediaFolder(account))
                    } else {
                        file = try? await account.imageFile(roomId: room, messageId: line.id, full: false, directory: mediaFolder(account))
                    }
                }
                guard !Task.isCancelled, let file else { return }
                let thumb = await UIImage(contentsOfFile: file.path)?.byPreparingThumbnail(ofSize: CGSize(width: 440, height: 440))
                if !Task.isCancelled { image = thumb }
            }
            .onDisappear { image = nil }
    }
}
