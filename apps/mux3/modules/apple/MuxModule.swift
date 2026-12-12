import SwiftUI
import UIKit

let exactModule: ExactModule.Type = MuxModule.self

// notification responses can arrive before exact creates the first native view.
extension AppDelegate {
    func application(_ application: UIApplication, willFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        ReminderAlerts.shared.install()
        return true
    }
}

final class MuxModule: ExactModule {
    let messenger = Messenger()

    override class var views: [String: ExactNativeFactory] {
        Dictionary(uniqueKeysWithValues: ["mux-inbox", "mux-thread", "mux-settings"].map { name in
            (name, ExactNativeFactory(for: MuxModule.self) { module, props, events in
                MuxScreen(name, model: module.messenger, props: props, events: events)
            })
        })
    }

    override func destroy() {
        messenger.stop()
    }
}

final class MuxScreen: ExactNativeInstance {
    private let container: ScreenContainer
    private let conversation: ThreadRoute?
    private let detail: Messenger?
    override var view: ExactNativeView { container }

    init(_ name: String, model: Messenger, props: [String: String], events: ExactNativeEvents) {
        // the thread reserves an empty message for back. every nonempty string is literal copy text.
        let back = { events.message("") }
        detail = name == "mux-inbox" ? nil : model
        detail?.detailShown = true
        let root: AnyView
        if name == "mux-thread", let chat = model.resolve(props["room"] ?? "") {
            let route = ThreadRoute(model: model, chat: chat)
            conversation = route
            root = AnyView(RoutedThread(route: route, back: back, copyText: { text in
                if !text.isEmpty { events.message(text) }
            }))
        } else if name == "mux-settings" {
            conversation = nil
            root = AnyView(SettingsScreen(model: model, back: back))
        } else if name == "mux-inbox" {
            conversation = nil
            root = AnyView(InboxScreen(model: model, open: events.message))
        } else {
            conversation = nil
            root = AnyView(Button("Return to inbox", action: back))
        }
        container = ScreenContainer(root: root, back: name == "mux-inbox" ? nil : back)
        super.init(events: events)
        model.start()
    }

    override func destroy() {
        conversation?.thread.close()
        container.detach()
        detail?.detailShown = false
    }
}

// mount the child on the controller that owns this exact route, including after a back swipe.
final class ScreenContainer: UIView, UIGestureRecognizerDelegate {
    private let host: UIHostingController<AnyView>

    private let back: (() -> Void)?

    init(root: AnyView, back: (() -> Void)?) {
        self.back = back
        host = UIHostingController(rootView: root)
        super.init(frame: .zero)
        backgroundColor = .systemBackground
        if back != nil {
            let edge = UIPanGestureRecognizer(target: self, action: #selector(swiped(_:)))
            edge.delegate = self
            edge.maximumNumberOfTouches = 1
            addGestureRecognizer(edge)
        }
    }

    // keep contract in charge of the stack even when the host disables interactive pop.
    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return true }
        let start = pan.location(in: self).x - pan.translation(in: self).x
        let speed = pan.velocity(in: self)
        return start < 30 && speed.x > abs(speed.y) && host.presentedViewController == nil
    }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        other.view is UIScrollView
    }

    @objc private func swiped(_ gesture: UIPanGestureRecognizer) {
        guard host.navigationController?.transitionCoordinator?.isInteractive != true else { return }
        let offset = max(0, gesture.translation(in: self).x)
        switch gesture.state {
        case .changed:
            if !UIAccessibility.isReduceMotionEnabled {
                host.view.transform = CGAffineTransform(translationX: offset * 0.35, y: 0)
            }
        case .ended where offset > bounds.width / 3 || (offset > 35 && gesture.velocity(in: self).x > 500):
            endEditing(true)
            back?()
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.15) { self.host.view.transform = .identity }
        default: break
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        var nextOwner = next
        while let responder = nextOwner {
            if let owner = responder as? UIViewController {
                guard host.parent !== owner else { return }
                detach()
                owner.addChild(host)
                host.view.frame = bounds
                host.view.autoresizingMask = [.flexibleHeight, .flexibleWidth]
                addSubview(host.view)
                host.didMove(toParent: owner)
                return
            }
            nextOwner = responder.next
        }
    }

    func detach() {
        guard host.parent != nil else { return }
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
    }
}
