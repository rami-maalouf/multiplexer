import Foundation
import ImageIO
import UniformTypeIdentifiers

// match the app's file grants. the provider cannot read the session database or write into
// a picker, camera or cache directory. reject aliases in both existing and new paths.
enum AttachmentFiles {
    static func url(_ path: String, writing: Bool) throws -> URL {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count >= 3, parts[0] == "app:",
              !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              !path.contains("\0"), !path.contains("\\") else { throw CocoaError(.fileReadInvalidFileName) }
        let manager = FileManager.default
        var file: URL
        switch (parts[1], parts[2]) {
        case ("data", "transcripts.json") where parts.count == 3, ("data", "reminders"):
            file = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        case ("tmp", "upload"), ("tmp", "copy"), ("tmp", "gifs"):
            file = manager.temporaryDirectory
        case ("tmp", "picked"), ("tmp", "camera"):
            guard !writing else { throw CocoaError(.fileWriteNoPermission) }
            file = manager.temporaryDirectory
        case ("cache", "matrix-media"), ("cache", "matrix-files"):
            guard !writing else { throw CocoaError(.fileWriteNoPermission) }
            file = manager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        default:
            throw CocoaError(.fileReadNoPermission)
        }
        for name in parts.dropFirst(2) {
            file.appendPathComponent(String(name))
            if (try? manager.destinationOfSymbolicLink(atPath: file.path)) != nil {
                throw CocoaError(.fileReadNoPermission)
            }
        }
        return file
    }

    static func perform(_ json: String) throws -> String {
        guard let request = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let op = request["op"] as? String, let path = request["path"] as? String
        else { throw CocoaError(.coderInvalidValue) }
        let manager = FileManager.default
        var result: [String: Any] = ["ok": true]
        switch op {
        case "mkdir":
            try manager.createDirectory(at: url(path, writing: true), withIntermediateDirectories: true)
        case "rm":
            let file = try url(path, writing: true)
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else { throw CocoaError(.fileWriteNoPermission) }
            try manager.removeItem(at: file)
        case "stat":
            let values = try url(path, writing: false).resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey,
                                                                               .fileSizeKey, .contentModificationDateKey])
            result = ["isFile": values.isRegularFile == true, "isDirectory": values.isDirectory == true,
                      "size": values.fileSize ?? 0, "modifiedMs": (values.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000]
        case "readFile":
            guard path.hasPrefix("app:/data/") else { throw CocoaError(.fileReadNoPermission) }
            do {
                result = ["text": try String(contentsOf: url(path, writing: false), encoding: .utf8)]
            } catch CocoaError.fileReadNoSuchFile {
                result = ["code": "ENOENT"]
            }
        case "writeFile", "atomicWriteFile":
            guard path.hasPrefix("app:/data/"), let text = request["text"] as? String
            else { throw CocoaError(.coderInvalidValue) }
            let target = try url(path, writing: true)
            try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        case "copyFile", "compressImage":
            guard let destination = request["destination"] as? String else { throw CocoaError(.coderInvalidValue) }
            let source = try url(path, writing: false)
            let target = try url(destination, writing: true)
            if op == "copyFile" {
                try manager.copyItem(at: source, to: target)
            } else {
                result = try compress(source, to: target, request: request)
                result["path"] = destination
            }
        default:
            throw CocoaError(.coderInvalidValue)
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self)
    }

    private static func compress(_ source: URL, to target: URL, request: [String: Any]) throws -> [String: Any] {
        guard let original = CGImageSourceCreateWithURL(source as CFURL, nil),
              var side = request["maxDimension"] as? Int, (1...8192).contains(side),
              let limit = request["maxBytes"] as? Int, limit > 0
        else { throw CocoaError(.fileReadCorruptFile) }
        let format = request["type"] as? String == "image/png" ? UTType.png : UTType.jpeg
        while side > 0 {
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceThumbnailMaxPixelSize: side]
            guard let image = CGImageSourceCreateThumbnailAtIndex(original, 0, options as CFDictionary)
            else { throw CocoaError(.fileReadCorruptFile) }
            for quality in format == .png ? [1.0] : [0.9, 0.75, 0.6] {
                let data = NSMutableData()
                guard let encoder = CGImageDestinationCreateWithData(data, format.identifier as CFString, 1, nil)
                else { throw CocoaError(.fileWriteUnknown) }
                CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
                guard CGImageDestinationFinalize(encoder) else { throw CocoaError(.fileWriteUnknown) }
                if data.length <= limit {
                    try (data as Data).write(to: target, options: .atomic)
                    return ["name": target.lastPathComponent, "type": format.preferredMIMEType ?? "image/jpeg",
                            "width": image.width, "height": image.height, "size": data.length]
                }
            }
            side = min(side, max(image.width, image.height)) * 3 / 4
        }
        throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "Image exceeds the requested size limit."])
    }
}
