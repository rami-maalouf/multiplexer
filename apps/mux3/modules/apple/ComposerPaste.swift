import Foundation
import UniformTypeIdentifiers

enum ComposerPaste: Equatable {
    case text
    case attachment(UTType)
    case fileReference

    init(_ types: [UTType]) {
        // photo providers can include a link, a caption or a still rendering of an animation.
        if types.contains(.gif) {
            self = .attachment(.gif)
        } else if let image = types.first(where: { $0.conforms(to: .image) }) {
            self = .attachment(image)
        } else {
            let file = types.contains { $0.conforms(to: .fileURL) }
            if !file && types.contains(where: { $0.conforms(to: .url) || $0.conforms(to: .text) }) {
                self = .text
            } else if let document = types.first(where: {
                $0.conforms(to: .data) && !$0.conforms(to: .url) && !$0.conforms(to: .text)
                    && $0.preferredFilenameExtension != nil
            }) {
                self = .attachment(document)
            } else {
                self = file ? .fileReference : .text
            }
        }
    }

    static func fileName(_ suggested: String?, type: UTType) -> String {
        let name = suggested?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let safe = !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\\")
            && name.rangeOfCharacter(from: .controlCharacters) == nil
        let base = safe ? name : "Attachment"
        guard let suffix = type.preferredFilenameExtension,
              (base as NSString).pathExtension.isEmpty else { return base }
        return base + "." + suffix
    }
}
