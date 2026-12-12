import ImageIO
import SwiftUI

// imageio advances the original file at its encoded frame rate without retaining
// every decoded frame in the transcript. still photos keep the normal image view.
enum AnimatedPhoto {
    static func source(_ url: URL) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              GIFCanvas(source)?.autoplay == true else { return nil }
        return url
    }

    final class Playback {
        private var current: URL?
        private var token: Token?
        private final class Token {}

        func show(_ file: URL?, in view: UIImageView) {
            if file == current { return }
            current = file
            token = nil
            guard let file else { return }
            let active = Token()
            token = active
            CGAnimateImageAtURLWithBlock(file as CFURL, nil) { [weak active, weak view] _, frame, stop in
                guard active != nil, let view else { stop.pointee = true; return }
                view.image = UIImage(cgImage: frame)
            }
        }
    }
}

struct GIFSurface: UIViewRepresentable {
    let file: URL
    func makeCoordinator() -> AnimatedPhoto.Playback { AnimatedPhoto.Playback() }

    func makeUIView(context: Context) -> UIImageView {
        let image = UIImageView()
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return image
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        context.coordinator.show(file, in: view)
    }

    static func dismantleUIView(_ view: UIImageView, coordinator: AnimatedPhoto.Playback) {
        coordinator.show(nil, in: view)
    }
}
