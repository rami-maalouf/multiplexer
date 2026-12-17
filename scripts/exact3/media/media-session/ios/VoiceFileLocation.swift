import Foundation

// playback accepts only the same two private, local sources the chat can produce.
enum VoiceFileLocation {
    static func resolve(_ path: String, files: FileManager = .default) -> URL? {
        let directory: URL
        let prefix: String
        if path.hasPrefix("app:/tmp/voice/") {
            prefix = "app:/tmp/voice/"
            directory = files.temporaryDirectory.appending(path: "voice", directoryHint: .isDirectory)
        } else if path.hasPrefix("app:/cache/matrix-media/") {
            prefix = "app:/cache/matrix-media/"
            directory = URL.cachesDirectory.appending(path: "matrix-media", directoryHint: .isDirectory)
        } else {
            return nil
        }
        let leaf = String(path.dropFirst(prefix.count))
        guard !leaf.isEmpty, !leaf.contains("/"), !leaf.contains("\0"), leaf != ".", leaf != ".." else { return nil }
        let file = directory.appending(path: leaf)
        guard let attributes = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              attributes.isRegularFile == true, attributes.isSymbolicLink != true else { return nil }
        return file
    }
}
