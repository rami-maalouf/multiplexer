#if os(iOS)
import UIKit
import ImageIO

// only the fullscreen viewer decodes the original. never open a network url from view props.
final class PhotoViewer: ExactNativeInstance {
    private let module: Matrix
    private let scroll = PhotoScrollView(frame: .zero)
    private var requested: URL?
    private var displayed: URL?
    private var load: DispatchWorkItem?

    override var view: ExactNativeView { scroll }

    init(_ module: Matrix, _ props: [String: String], _ events: ExactNativeEvents) {
        self.module = module
        super.init(events: events)
        scroll.tapped = { [weak self] in self?.events.message("toggle") }
        try? setProps(props)
    }

    override func setProps(_ props: [String: String]) throws {
        scroll.accessibilityLabel = props["description-text"]
        let preview = module.appFile(props["preview-path"] ?? "")
        let original = module.appFile(props["original-path"] ?? "")
        guard let target = original ?? preview, target != requested else { return }
        requested = target
        load?.cancel()
        let first = displayed == nil && preview != target ? preview : nil
        let job = DispatchWorkItem { [weak self] in
            if let first, let small = Self.decode(first, limit: 1024) {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.requested == target, self.displayed == nil else { return }
                    self.scroll.show(small.image)
                    self.displayed = first
                }
            }
            let decoded = Self.decode(target, limit: 4096)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requested == target else { return }
                guard let decoded else {
                    if original != nil { self.events.message("unreadable") }
                    return
                }
                self.displayed = target
                self.scroll.show(decoded.image)
                if decoded.animated && !UIAccessibility.isReduceMotionEnabled {
                    CGAnimateImageAtURLWithBlock(target as CFURL, nil) { [weak self] _, frame, stop in
                        guard let self, self.displayed == target else { stop.pointee = true; return }
                        self.scroll.picture.image = UIImage(cgImage: frame)
                    }
                }
            }
        }
        load = job
        DispatchQueue.global(qos: .userInitiated).async(execute: job)
    }

    // downsample before allocating a display bitmap, respecting the camera's orientation.
    private static func decode(_ url: URL, limit: Int) -> (image: UIImage, animated: Bool)? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true,
                                        kCGImageSourceThumbnailMaxPixelSize: limit]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return (UIImage(cgImage: frame), CGImageSourceGetCount(source) > 1)
    }

    override func destroy() {
        load?.cancel()
        requested = nil
        displayed = nil
        scroll.picture.image = nil
    }
}
#endif
