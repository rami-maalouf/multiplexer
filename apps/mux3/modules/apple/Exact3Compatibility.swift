import UIKit

// exact3 79621c62 uses camel case in the host and lowercase in the scene.
extension SceneNativeEvent {
    static var controlChange: Self { .controlchange }
    static var hoverEnter: Self { .hoverenter }
    static var hoverLeave: Self { .hoverleave }
}

// the host's one-argument method shadows its generated two-argument hook.
extension SessionView {
    @MainActor func retireNativeView(_ owner: SessionView, _ child: UIView) {
        owner.retireNativeView(child)
    }
}
