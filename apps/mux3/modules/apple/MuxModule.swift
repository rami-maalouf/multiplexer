import SwiftUI
import UIKit

let exactModule: ExactModule.Type = MuxModule.self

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
    private let conversation: Conversation?
    override var view: ExactNativeView { container }

    init(_ name: String, model: Messenger, props: [String: String], events: ExactNativeEvents) {
        let back = { events.change("back") }
        let root: AnyView
        if name == "mux-thread", let chat = model.resolve(props["room"] ?? "") {
            let thread = Conversation(model, chat)
            conversation = thread
            root = AnyView(ThreadScreen(thread: thread, model: model, back: back))
        } else if name == "mux-settings" {
            conversation = nil
            root = AnyView(SettingsScreen(model: model, back: back))
        } else if name == "mux-inbox" {
            conversation = nil
            root = AnyView(InboxScreen(model: model, open: events.change))
        } else {
            conversation = nil
            root = AnyView(Button("Return to inbox", action: back))
        }
        container = ScreenContainer(root: root)
        super.init(events: events)
        model.start()
    }

    override func destroy() {
        conversation?.close()
        container.detach()
    }
}

// mount the child on the controller that owns this exact route, including after a back swipe.
final class ScreenContainer: UIView {
    private let host: UIHostingController<AnyView>

    init(root: AnyView) {
        host = UIHostingController(rootView: root)
        super.init(frame: .zero)
        backgroundColor = .systemBackground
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
