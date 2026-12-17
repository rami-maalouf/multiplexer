import ExactAppModules
import UIKit

final class LayoutModule: ExactModule {
    override class var views: [String: ExactNativeFactory] {
        [
            Fade.tag: Fade.factory { _, events in Fade(events: events) },
            Ring.tag: Ring.factory { _, events in Ring(events: events) },
        ]
    }
}

private final class Fade: LocalLayout_ScreenFade {
    private let surface = FadeSurface()
    override var view: UIView { surface }

    override func update(_ props: Props) {
        surface.kind = props.kind
    }
}

private final class Ring: LocalLayout_TransferRing {
    private let surface = RingSurface()
    override var view: UIView { surface }

    override init(events: ExactNativeEvents) {
        super.init(events: events)
        surface.isOpaque = false
        surface.backgroundColor = .clear
        surface.isAccessibilityElement = true
        surface.accessibilityLabel = "Uploading"
        surface.accessibilityTraits = .updatesFrequently
    }

    override func update(_ props: Props) {
        surface.progress = min(1, max(0, props.fraction))
        surface.ink = props.ink
        surface.track = props.track
        surface.setNeedsDisplay()
        surface.accessibilityValue = surface.progress.formatted(.percent.precision(.fractionLength(0)))
    }
}

private final class RingSurface: UIView {
    var progress = 0.0
    var ink = ""
    var track = ""

    private func color(_ name: String) -> UIColor {
        if name == "-exact-label" { return .label }
        if name == "rgba(255, 255, 255, 0.3)" { return .white.withAlphaComponent(0.3) }
        guard name.count == 7, name.hasPrefix("#"), let value = UInt32(name.dropFirst(), radix: 16) else { return .white }
        return UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                       blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    override func draw(_ rect: CGRect) {
        let side = min(bounds.width, bounds.height)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let start = -CGFloat.pi / 2
        for (fraction, paint) in [(1.0, track), (max(0.001, progress), ink)] {
            let path = UIBezierPath(arcCenter: center, radius: 13 * side / 32, startAngle: start,
                                    endAngle: start + 2 * .pi * fraction, clockwise: true)
            path.lineCapStyle = .round
            path.lineWidth = 3 * side / 32
            color(paint).setStroke()
            path.stroke()
        }
    }
}

private final class FadeSurface: UIView {
    let tint = CAGradientLayer()
    let falloff = CAGradientLayer()
    let material = UIVisualEffectView()
    var kind = "" { didSet { if kind != oldValue { refresh() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        addSubview(material)
        material.layer.mask = falloff
        layer.addSublayer(tint)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: FadeSurface, _: UITraitCollection) in
            view.refresh()
        }
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        material.frame = bounds
        falloff.frame = material.bounds
        tint.frame = bounds
        CATransaction.commit()
    }

    private func refresh() {
        let dark = traitCollection.userInterfaceStyle == .dark
        let base: UIColor = dark ? .black : .white
        let top = !kind.contains("bottom")
        let blur = kind == "top" || kind == "bottom"
        let stops: [(Double, Double)]
        let paint: UIColor
        switch kind {
        case "top":
            paint = base.withAlphaComponent(dark ? 0.6 : 0.55)
            stops = [(0, 1), (0.3, 1), (0.37, 0.972), (0.44, 0.896), (0.51, 0.784),
                     (0.58, 0.648), (0.65, 0.5), (0.72, 0.352), (0.79, 0.216),
                     (0.86, 0.104), (0.93, 0.028), (1, 0)]
        case "top-solid":
            paint = base
            stops = [(0, 1), (0.4, 1), (1, 0)]
        case "media-top", "media-bottom":
            paint = .black
            stops = [(0, top ? 0.75 : 0.85), (0.65, top ? 0.5 : 0.55), (1, 0)]
        case "reply":
            // both edges meet the same backdrop. keep its blur continuous.
            paint = base
            stops = [(0, 0), (0.4, 0.12), (1, 0)]
        case "bottom":
            paint = base.withAlphaComponent(dark ? 0.65 : 0.6)
            stops = [(0, 1), (0.55, 1), (0.64, 0.94), (0.73, 0.8), (0.82, 0.56), (0.91, 0.24), (1, 0)]
        default:
            paint = kind == "bottom-solid" ? base : base.withAlphaComponent(dark ? 0.6 : 0.55)
            stops = [(0, 1), (1, 0)]
        }
        material.effect = blur ? UIBlurEffect(style: dark ? .dark : .systemUltraThinMaterial) : nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for gradient in [tint, falloff] {
            gradient.startPoint = CGPoint(x: 0.5, y: top ? 0 : 1)
            gradient.endPoint = CGPoint(x: 0.5, y: top ? 1 : 0)
            gradient.locations = stops.map { NSNumber(value: $0.0) }
        }
        tint.colors = stops.map { paint.withAlphaComponent(paint.cgColor.alpha * $0.1).cgColor }
        falloff.colors = stops.map { UIColor.black.withAlphaComponent((top ? 0.85 : 1) * $0.1).cgColor }
        CATransaction.commit()
    }
}
