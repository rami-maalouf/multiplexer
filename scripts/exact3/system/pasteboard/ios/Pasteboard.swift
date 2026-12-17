import ExactAppModules
import UIKit
import UniformTypeIdentifiers
import struct ExactModules.CallContext

final class PasteboardModule: ExactModule {
    func copyCachedPhoto(context: CallContext, args: LocalPasteboard_CopyCachedPhotoArgs) async throws -> Bool {
        // only the full-size, hashed image files created by the matrix cache may be copied.
        let prefix = "app:/cache/matrix-media/"
        let name = String(args.path.dropFirst(prefix.count))
        guard args.path.hasPrefix(prefix),
              name.wholeMatch(of: /[a-f0-9]{32}\.(jpg|png|webp|gif|heic)/) != nil else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        let cache = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let file = cache.resolvingSymlinksInPath().appendingPathComponent("matrix-media").appendingPathComponent(name)
        guard file.resolvingSymlinksInPath() == file else { throw CocoaError(.fileReadNoPermission) }
        let png = try await ClipboardPhoto.png(from: file)
        try Task.checkCancellation()
        guard UIApplication.shared.applicationState == .active else { throw CocoaError(.userCancelled) }
        UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
        return true
    }
}
