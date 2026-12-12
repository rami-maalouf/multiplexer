#if os(iOS)
import UIKit

// keep the zoom geometry independent of the resolution of the current image.
final class PhotoScrollView: UIScrollView, UIScrollViewDelegate {
    let picture = UIImageView()
    var tapped: (() -> Void)?
    private var viewport = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        maximumZoomScale = 8
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        scrollsToTop = false
        clipsToBounds = true
        picture.contentMode = .scaleAspectFit
        addSubview(picture)
        let single = UITapGestureRecognizer(target: self, action: #selector(singleTap))
        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTap(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        addGestureRecognizer(single)
        addGestureRecognizer(double)
        isAccessibilityElement = true
        accessibilityTraits = [.image, .adjustable]
        accessibilityHint = "Swipe up or down to zoom."
    }

    required init?(coder: NSCoder) { nil }

    func show(_ image: UIImage) {
        picture.image = image
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let size = picture.image?.size, size.width > 0, size.height > 0,
              bounds.width > 0, bounds.height > 0 else { return }
        let fit = min(bounds.width / size.width, bounds.height / size.height)
        let target = CGSize(width: size.width * fit, height: size.height * fit)
        // thumbnails may be a pixel off. replacing one must not interrupt a live pinch.
        if viewport != bounds.size || abs(picture.bounds.width - target.width) > 1 ||
            abs(picture.bounds.height - target.height) > 1 {
            let oldSize = picture.frame.size
            let scale = zoomScale
            let focus = CGPoint(x: (contentOffset.x + viewport.width / 2 - picture.frame.minX) / max(1, oldSize.width),
                                y: (contentOffset.y + viewport.height / 2 - picture.frame.minY) / max(1, oldSize.height))
            viewport = bounds.size
            zoomScale = 1
            picture.frame = CGRect(origin: .zero, size: target)
            contentSize = target
            zoomScale = scale
            contentOffset = CGPoint(x: offset(focus.x, length: picture.frame.width, visible: viewport.width),
                                    y: offset(focus.y, length: picture.frame.height, visible: viewport.height))
        }
        centerPicture()
    }

    private func offset(_ fraction: CGFloat, length: CGFloat, visible: CGFloat) -> CGFloat {
        max(0, min(fraction * length - visible / 2, length - visible))
    }

    private func centerPicture() {
        picture.center = CGPoint(x: max(bounds.width, picture.frame.width) / 2,
                                 y: max(bounds.height, picture.frame.height) / 2)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerPicture() }

    @objc private func singleTap() { tapped?() }

    @objc private func doubleTap(_ tap: UITapGestureRecognizer) {
        toggleZoom(at: tap.location(in: picture), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func toggleZoom(at point: CGPoint, animated: Bool) {
        guard picture.image != nil else { return }
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: animated)
        } else {
            let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: animated)
        }
    }

    override func accessibilityIncrement() { setZoomScale(min(zoomScale * 2, maximumZoomScale), animated: false) }
    override func accessibilityDecrement() { setZoomScale(max(zoomScale / 2, minimumZoomScale), animated: false) }
}
#endif
