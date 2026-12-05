#if os(iOS)
import UIKit

// overscroll lights: pulling a list past its top or bottom edge opens a mesh
// gradient in the logo's colors behind the rows. a few very large, very soft
// clouds overlap and blend, with no edge, line or dot, and drift slowly while
// the list is pulled. the view sits behind the list and follows the list's
// own scroll offset in uikit's scroll frame, so the app's state and exact's
// runner do no work during a pull.
//
// props: `scroller` is the list's testId; `bottom-padding` is the list's
// bottom padding, so the bottom clouds hang from the last row, not from the
// space under the floating bar; `reduced` ("true") keeps the light and drops
// every movement; `seam` ("top") draws only the 1-point strip of the top clouds at the content's
// top edge, for an instance placed in front of the list: the header's cover for the list's first
// separator is the page's color there, so the same light over it shows no line.

/// The pure math of the effect.
enum OverscrollMath {
    /// The pull distance at which the light reaches half its strength.
    static let halfDistance: CGFloat = 160
    /// One full loop of the drift, in milliseconds.
    static let loopMs: Double = 12000

    /// Points the content is pulled past its top and bottom edges; zero inside the range.
    static func distances(offset: CGFloat, contentHeight: CGFloat, viewportHeight: CGFloat,
                          insetTop: CGFloat, insetBottom: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        let minOffset = -insetTop
        let maxOffset = max(minOffset, contentHeight + insetBottom - viewportHeight)
        return (max(0, minOffset - offset), max(0, offset - maxOffset))
    }

    /// A pull eased into 0..1: small pulls stay subtle, a long "rope climb"
    /// approaches but never passes full strength.
    static func intensity(_ distance: CGFloat) -> CGFloat {
        distance > 0 ? distance / (distance + halfDistance) : 0
    }

    /// The drift of cloud `index` at `time` (one loop per unit). Every wave has a
    /// whole number of cycles per loop, so the loop has no seam, and each cloud
    /// has its own phase, speed and direction.
    static func motion(time: Double, index: Int) -> (dx: CGFloat, dy: CGFloat, scale: CGFloat, flicker: CGFloat) {
        let turn = time * 2 * .pi
        let phase = Double(index) * 1.7
        let direction: Double = index % 2 == 0 ? 1 : -1
        let slow = Double(1 + index % 2)
        let fast = Double(2 + index % 3)
        return (CGFloat(0.3 * sin(direction * slow * turn + phase)),
                CGFloat(0.2 * sin(fast * turn + 2 * phase)),
                CGFloat(1 + 0.2 * sin(slow * turn + 1.3 * phase)),
                CGFloat(0.75 + 0.25 * sin(direction * fast * turn + 0.7 * phase)))
    }
}

/// The logo's colors (docs/brand.md): turquoise, blue and the lime highlight.
private let logoColors: [UIColor] = [
    UIColor(red: 0x57 / 255, green: 0xDE / 255, blue: 0xD4 / 255, alpha: 1),
    UIColor(red: 0x51 / 255, green: 0x9A / 255, blue: 0xFF / 255, alpha: 1),
    UIColor(red: 0xD4 / 255, green: 0xF4 / 255, blue: 0x6A / 255, alpha: 1),
]

/// One cloud: `x` its center as a fraction of the width, `distance` points from
/// the content edge, `rx` and `ry` its half width and half height as fractions
/// of the width, and `tone` a logo color. Lime, the logo's small highlight, is
/// the smallest cloud.
private struct Cloud { let x, distance, rx, ry: CGFloat; let tone: Int }
private let clouds: [Cloud] = [
    Cloud(x: 0.05, distance: 40, rx: 0.75, ry: 0.85, tone: 0),
    Cloud(x: 0.7, distance: 20, rx: 0.65, ry: 0.7, tone: 2),
    Cloud(x: 1.0, distance: 200, rx: 0.8, ry: 0.95, tone: 1),
    Cloud(x: 0.25, distance: 340, rx: 0.85, ry: 0.9, tone: 0),
    Cloud(x: 0.6, distance: 520, rx: 0.9, ry: 1, tone: 1),
]

final class OverscrollLightsView: UIView {
    let top = CALayer(), bottom = CALayer()
    /// Called when the view joins a window or is laid out, so the instance can find its list.
    var attached: (() -> Void)?
    /// Only a strip of the top clouds over the content's top edge (the `seam` prop).
    var seam = false { didSet { layer.mask = seam ? strip : nil } }
    private let strip = CALayer()
    private var topClouds: [CAGradientLayer] = [], bottomClouds: [CAGradientLayer] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        backgroundColor = .clear
        accessibilityElementsHidden = true
        strip.backgroundColor = UIColor.black.cgColor
        for (edge, list) in [(top, \OverscrollLightsView.topClouds), (bottom, \OverscrollLightsView.bottomClouds)] {
            edge.opacity = 0
            edge.isHidden = true
            layer.addSublayer(edge)
            self[keyPath: list] = clouds.map { cloud in
                let light = CAGradientLayer()
                light.type = .radial
                light.startPoint = CGPoint(x: 0.5, y: 0.5)
                light.endPoint = CGPoint(x: 1, y: 1)
                let color = logoColors[cloud.tone % logoColors.count]
                // a long, gentle falloff, so neighbors blend with no edge
                light.colors = [1, 0.85, 0.35, 0].map { color.withAlphaComponent($0).cgColor }
                light.locations = [0, 0.4, 0.75, 1]
                edge.addSublayer(light)
                return light
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        attached?()
    }

    // never a touch's target: the list under it scrolls.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

    override func layoutSubviews() {
        super.layoutSubviews()
        attached?()
    }

    /// Lay the clouds out for the pull: `topEdge` and `bottomEdge` are the
    /// content's edges in this view, `time` the drift in loops.
    func place(top topDistance: CGFloat, bottom bottomDistance: CGFloat, topEdge: CGFloat, bottomEdge: CGFloat,
               time: Double, reduced: Bool) {
        let width = bounds.width
        guard width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // exactly the header's 1-point cover: a taller strip would draw the light twice beside it
        if seam { strip.frame = CGRect(x: 0, y: topEdge, width: width, height: 1) }
        for (isTop, distance, edge, list) in [(true, topDistance, top, topClouds), (false, seam ? 0 : bottomDistance, bottom, bottomClouds)] {
            let intensity = OverscrollMath.intensity(distance)
            // faint at a small pull, full well before the pull ends
            let opacity = min(1, 1.5 * intensity)
            edge.isHidden = opacity <= 0
            edge.opacity = Float(opacity)
            guard opacity > 0 else { continue }
            let anchor = isTop ? topEdge : bottomEdge
            for (index, light) in list.enumerated() {
                let cloud = clouds[index]
                let motion = OverscrollMath.motion(time: time, index: index)
                let rx = cloud.rx * width, ry = cloud.ry * width
                // the clouds climb away from the content as the pull grows. a third
                // of each cloud's height is kept clear of the content edge, so they
                // stay in the opened gap and reach only a little behind the rows.
                let away = ry / 3 + cloud.distance * (0.6 + 0.8 * (reduced ? 0 : intensity)) + motion.dy * ry
                light.bounds = CGRect(x: 0, y: 0, width: rx * 2, height: ry * 2)
                light.position = CGPoint(x: cloud.x * width + motion.dx * rx, y: isTop ? anchor - away : anchor + away)
                light.setAffineTransform(CGAffineTransform(scaleX: motion.scale, y: motion.scale))
                light.opacity = Float(motion.flicker)
            }
        }
        CATransaction.commit()
    }
}

final class OverscrollLightsInstance: ExactNativeInstance {
    private let lights = OverscrollLightsView()
    private let module: Matrix
    private var scrollerId = ""
    private var bottomPadding: CGFloat = 0
    private var reduced = false
    private weak var scroller: UIScrollView?
    private var watches: [NSKeyValueObservation] = []
    private var ticket: ExactTicket?
    private var lastFrame: Double?
    /// The drift, in loops; a new pull resumes where the last one ended.
    private var time: Double = 0
    private var pulled = (top: CGFloat(0), bottom: CGFloat(0))

    override var view: ExactNativeView { lights }

    init(_ module: Matrix, _ props: [String: String], _ events: ExactNativeEvents) {
        self.module = module
        super.init(events: events)
        try? setProps(props)
        lights.attached = { [weak self] in self?.attach() }
    }

    override func setProps(_ props: [String: String]) throws {
        scrollerId = props["scroller"] ?? ""
        bottomPadding = CGFloat(Double(props["bottom-padding"] ?? "") ?? 0)
        reduced = props["reduced"] == "true"
        lights.seam = props["seam"] == "top"
        if reduced { stopDrift() }
        attach()
        update()
    }

    override func destroy() {
        stopDrift()
        watches = []
        lights.attached = nil
    }

    /// Find the list by its testId in this window and follow its offset.
    private func attach() {
        guard let window = lights.window, !scrollerId.isEmpty else { return }
        if let scroller, scroller.window === window, !watches.isEmpty { return }
        guard let found = Self.scrollView(scrollerId, in: window) else { return }
        scroller = found
        watches = [
            found.observe(\.contentOffset, options: []) { [weak self] _, _ in self?.update() },
            found.observe(\.contentSize, options: []) { [weak self] _, _ in self?.update() },
        ]
        update()
    }

    private static func scrollView(_ id: String, in view: UIView) -> UIScrollView? {
        if view.accessibilityIdentifier == id {
            if let scroll = view as? UIScrollView { return scroll }
            // the testId may sit on a wrapper around the scroll view
            if let inner = firstScrollView(in: view) { return inner }
        }
        for child in view.subviews {
            if let found = scrollView(id, in: child) { return found }
        }
        return nil
    }

    private static func firstScrollView(in view: UIView) -> UIScrollView? {
        for child in view.subviews {
            if let scroll = child as? UIScrollView { return scroll }
        }
        for child in view.subviews {
            if let found = firstScrollView(in: child) { return found }
        }
        return nil
    }

    private func update() {
        guard let scroller, scroller.window != nil, lights.window != nil else {
            if pulled != (0, 0) { pulled = (0, 0); stopDrift(); lights.place(top: 0, bottom: 0, topEdge: 0, bottomEdge: 0, time: time, reduced: reduced) }
            return
        }
        let inset = scroller.adjustedContentInset
        let size = scroller.contentSize
        let now = OverscrollMath.distances(offset: scroller.contentOffset.y, contentHeight: size.height,
                                           viewportHeight: scroller.bounds.height, insetTop: inset.top, insetBottom: inset.bottom)
        // inside the range nothing is drawn, so idle scrolling does no work here
        if now == (0, 0) && pulled == (0, 0) { return }
        pulled = now
        if now == (0, 0) { stopDrift() } else if !reduced { startDrift() }
        draw()
    }

    private func draw() {
        guard let scroller else { return }
        let topEdge = scroller.convert(CGPoint(x: 0, y: 0), to: lights).y
        // the last row's edge: the list's bottom padding is room for the floating bar
        let bottomEdge = scroller.convert(CGPoint(x: 0, y: scroller.contentSize.height - bottomPadding), to: lights).y
        lights.place(top: pulled.top, bottom: pulled.bottom, topEdge: topEdge, bottomEdge: bottomEdge,
                     time: time, reduced: reduced)
    }

    private func startDrift() {
        guard ticket == nil else { return }
        lastFrame = nil
        ticket = module.context.frames { [weak self] frame in
            guard let self else { return }
            if let last = self.lastFrame {
                // whole loops are dropped: every wave repeats each loop, so the jump is seamless
                self.time = (self.time + (frame.now - last) / OverscrollMath.loopMs).truncatingRemainder(dividingBy: 1)
            }
            self.lastFrame = frame.now
            self.draw()
        }
    }

    private func stopDrift() {
        ticket?.stop()
        ticket = nil
        lastFrame = nil
    }
}

#endif
