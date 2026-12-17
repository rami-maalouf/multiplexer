import CoreTransferable
import Foundation
import ImageIO
import MatrixCore
import UniformTypeIdentifiers

// the picker lends us its file only until its callback returns. make one owned
// copy per preview and remove it as soon as the queue has accepted the message.
struct AttachmentDraft: Identifiable, Transferable, Sendable {
    let id = UUID()
    let attachment: Attachment
    let kind: ChatLine.Media
    var file: URL { attachment.file }
    static let staging = URL.temporaryDirectory.appending(path: "mux3-composer", directoryHint: .isDirectory)

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { incoming in
            try document(incoming.file)
        }
        FileRepresentation(importedContentType: .gif) { incoming in
            try photo(from: incoming.file)
        }
        FileRepresentation(importedContentType: .image) { incoming in
            try photo(from: incoming.file)
        }
    }

    static func photo(from url: URL) throws -> Self {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw CocoaError(.fileReadCorruptFile) }
        return try photo(source: source, original: url)
    }

    static func photo(data: Data) throws -> Self {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw CocoaError(.fileReadCorruptFile) }
        return try photo(source: source)
    }

    private static func photo(source: CGImageSource, original: URL? = nil) throws -> Self {
        try staged { folder in
            // rotate into pixel space and leave the original camera and location metadata behind.
            func jpeg(_ name: String, side: Int) throws -> Attachment.Thumbnail {
                let output = folder.appending(path: name)
                let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                               kCGImageSourceCreateThumbnailWithTransform: true,
                               kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary
                guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
                      let writer = CGImageDestinationCreateWithURL(output as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
                else { throw CocoaError(.fileReadCorruptFile) }
                CGImageDestinationAddImage(writer, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
                guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
                return Attachment.Thumbnail(file: output, mimetype: "image/jpeg", size: try size(output),
                                            width: image.width, height: image.height)
            }
            let small = try jpeg("Thumbnail.jpg", side: 640)
            if let original, let canvas = GIFCanvas(source) {
                let file = folder.appending(component: "Animation.gif")
                try FileManager.default.copyItem(at: original, to: file)
                let gif = Attachment(file: file, mimetype: "image/gif", size: try size(file),
                                     kind: .photo(width: canvas.width, height: canvas.height), thumbnail: small)
                return Self(attachment: gif, kind: .photo)
            }
            let picture = try jpeg("Photo.jpg", side: 4096)
            let attachment = Attachment(file: picture.file, mimetype: picture.mimetype, size: picture.size,
                                        kind: .photo(width: picture.width, height: picture.height), thumbnail: small)
            return Self(attachment: attachment, kind: .photo)
        }
    }

    @MainActor static func pasted(_ provider: NSItemProvider) async throws -> Self {
        guard case let .attachment(type) = ComposerPaste(provider.registeredContentTypes) else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let name = ComposerPaste.fileName(provider.suggestedName, type: type)
        return try await withCheckedThrowingContinuation { continuation in
            // copy only the representation lent by ios. never open a path from the clipboard.
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
                continuation.resume(with: Result {
                    guard let url else { throw error ?? CocoaError(.fileReadCorruptFile) }
                    if type.conforms(to: .image) { return try photo(from: url) }
                    return try document(url, name: name, type: type)
                })
            }
        }
    }

    static func document(_ url: URL, name: String? = nil, type: UTType? = nil) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentTypeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
        return try staged { folder in
            let file = folder.appending(component: url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: file)
            let mime = (type ?? values.contentType)?.preferredMIMEType ?? "application/octet-stream"
            return Self(attachment: Attachment(file: file, name: name, mimetype: mime,
                                               size: try size(file), kind: .file), kind: .file)
        }
    }

    private static func size(_ url: URL) throws -> Int {
        guard let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return bytes
    }

    private static func staged(make: (URL) throws -> Self) throws -> Self {
        let folder = staging.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do { return try make(folder) }
        catch { try? FileManager.default.removeItem(at: folder); throw error }
    }

    func remove() {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
}

extension Conversation {
    func send(_ item: AttachmentDraft, caption: String) async -> Bool {
        guard !sending, editing == nil else { return false }
        sending = true
        defer { sending = false }
        let original = draft
        do {
            if let account = messenger.account {
                try await account.sendAttachment(roomId: room, attachment: item.attachment,
                                                 caption: caption.isEmpty ? nil : caption, replyTo: original.quote?.id)
                requestRefresh()
            } else if messenger.isSample {
                appendSample(text: caption, quote: original.quote, file: item.file, kind: item.kind)
            } else { return false }
            if draft == original { draft = ComposerDraft(quote: focusedReplyID == nil ? nil : original.quote) }
            messenger.drafts[room] = draft
            persist()
            return true
        } catch { return false }
    }
}
