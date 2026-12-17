import ExactAppModules
import ImageIO
import PhotosUI
import UniformTypeIdentifiers
import struct ExactModules.CallContext

final class PickerModule: ExactModule {
    func chooseAttachments(context: CallContext, args: LocalPicker_ChooseAttachmentsArgs) async throws -> PickerSelection {
        try await self.context.present(context) { presenter, reply in
            let delegate = PickerDelegate(reply, singleImage: args.kind == "group" || args.kind == "space")
            let picker: UIViewController
            switch args.kind {
            case "files":
                let documents = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
                documents.allowsMultipleSelection = true
                documents.delegate = delegate
                picker = documents
            case "photos", "group", "space":
                var configuration = PHPickerConfiguration()
                configuration.preferredAssetRepresentationMode = .compatible
                configuration.filter = delegate.singleImage ? .images : .any(of: [.images, .videos])
                configuration.selectionLimit = delegate.singleImage ? 1 : 0
                if !delegate.singleImage { configuration.selection = .ordered }
                let photos = PHPickerViewController(configuration: configuration)
                photos.delegate = delegate
                picker = photos
            default:
                throw CocoaError(.coderInvalidValue)
            }
            picker.presentationController?.delegate = delegate
            presenter.present(picker, animated: true)
            return { [weak picker, delegate] in
                delegate.cancel()
                picker?.dismiss(animated: false)
            }
        }
    }
}

@MainActor
private final class PickerDelegate: NSObject, PHPickerViewControllerDelegate, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    private let reply: ExactSDKReply<PickerSelection>
    let singleImage: Bool
    private var loading: Task<Void, Never>?

    init(_ reply: ExactSDKReply<PickerSelection>, singleImage: Bool) {
        self.reply = reply
        self.singleImage = singleImage
    }

    func cancel() {
        loading?.cancel()
        reply.send(PickerSelection(files: []))
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { cancel() }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { cancel() }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        load(urls) { url in
            try await Task.detached { try Import.copy(url) }.value
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        let allowed: [UTType] = singleImage
            ? [.png, .webP, .jpeg]
            : [.gif, .png, .webP, .jpeg, .mpeg4Movie, .quickTimeMovie, .mpeg]
        load(results) { result in
            let provider = result.itemProvider
            guard let type = allowed.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) })
            else { throw CocoaError(.fileReadUnsupportedScheme) }
            let name = provider.suggestedName
            return try await withCheckedThrowingContinuation { continuation in
                provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
                    // the photo provider revokes the temporary url when this callback returns.
                    continuation.resume(with: Result {
                        guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
                        return try Import.copy(url, type: type, name: name)
                    })
                }
            }
        }
    }

    private func load<Item>(_ items: [Item], copy: @escaping @MainActor (Item) async throws -> Import) {
        loading = Task { [reply] in
            var imports: [Import] = []
            do {
                for item in items {
                    try Task.checkCancellation()
                    imports.append(try await copy(item))
                }
                try Task.checkCancellation()
                if reply.send(PickerSelection(files: imports.map(\.file))) { return }
            } catch {
                reply.fail(error)
            }
            for item in imports { try? FileManager.default.removeItem(at: item.directory) }
        }
    }
}

private struct Import: Sendable {
    let file: SelectedFile
    let directory: URL

    static func copy(_ source: URL, type requestedType: UTType? = nil, name suggested: String? = nil) throws -> Import {
        let manager = FileManager.default
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentTypeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize
        else { throw CocoaError(.fileReadNoPermission) }
        let type = requestedType ?? values.contentType ?? .data
        var name = suggested ?? source.lastPathComponent
        if requestedType != nil, let ext = type.preferredFilenameExtension {
            name = (name as NSString).deletingPathExtension + "." + ext
        }
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\\"), !name.contains("\0")
        else { throw CocoaError(.fileReadInvalidFileName) }
        let folder = UUID().uuidString
        let directory = manager.temporaryDirectory.appending(path: "picked/" + folder, directoryHint: .isDirectory)
        let destination = directory.appending(component: name)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            try manager.copyItem(at: source, to: destination)
            let image = type.conforms(to: .image) ? CGImageSourceCreateWithURL(destination as CFURL, nil) : nil
            let properties = image.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
            let file = SelectedFile(
                path: "app:/tmp/picked/" + folder + "/" + name, name: name,
                type: type.preferredMIMEType ?? "application/octet-stream", size: Double(size),
                width: properties?[kCGImagePropertyPixelWidth] as? Double ?? 0,
                height: properties?[kCGImagePropertyPixelHeight] as? Double ?? 0)
            return Import(file: file, directory: directory)
        } catch {
            try? manager.removeItem(at: directory)
            throw error
        }
    }
}
