import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ClipboardPhoto {
    // copy the displayed orientation without carrying over camera or location metadata.
    static func png(from file: URL) async throws -> Data {
        try Task.checkCancellation()
        guard file.isFileURL, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let limit = 2_000_000
        var side = 2048
        while side > 0 {
            try Task.checkCancellation()
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                           kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary
            let data = NSMutableData()
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
                  let writer = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileReadCorruptFile) }
            CGImageDestinationAddImage(writer, image, nil)
            guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
            if data.length <= limit { return data as Data }
            let ratio = sqrt(Double(limit) / Double(data.length))
            side = Int(Double(max(image.width, image.height)) * ratio * 0.96)
        }
        throw CocoaError(.fileWriteUnknown)
    }
}
