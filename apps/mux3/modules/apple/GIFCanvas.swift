import Foundation
import ImageIO
import UniformTypeIdentifiers

struct GIFCanvas {
    let width: Int
    let height: Int

    init?(_ source: CGImageSource) {
        // a frame may cover only part of the canvas, and the file-level pixel width can be absent.
        guard CGImageSourceGetType(source) == UTType.gif.identifier as CFString,
              CGImageSourceGetCount(source) > 1,
              let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any],
              let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any],
              let width = gif[kCGImagePropertyGIFCanvasPixelWidth] as? Int, width > 0,
              let height = gif[kCGImagePropertyGIFCanvasPixelHeight] as? Int, height > 0 else { return nil }
        self.width = width
        self.height = height
    }

    var autoplay: Bool { width <= 4_194_304 / height }
}
