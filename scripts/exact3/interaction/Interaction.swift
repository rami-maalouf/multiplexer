import ExactAppModules
import UIKit
import UniformTypeIdentifiers

// a view in the same session as the composer. leave rendering, field growth,
// text input, autocorrection and undo entirely to exact's uitextview.
final class ConversationAnchor: ExactNativeInstance {
    private let anchor = ComposerObserver()
    override var view: UIView { anchor }

    init(_ module: Matrix, _ props: [String: String], _ events: ExactNativeEvents) throws {
        super.init(events: events)
        module.composerAnchor = anchor
        anchor.isUserInteractionEnabled = false
        anchor.deliver = { [weak self] paths in try? self?.events.event("pasted", [paths]) }
        try setProps(props)
    }

    override func setProps(_ props: [String: String]) throws {
        anchor.update(room: props["room"] ?? "", editing: props["editing"] ?? "",
                      enabled: props["enabled"] == "true")
    }

    override func destroy() {
        anchor.deliver = nil
        anchor.detach()
    }
}

private final class ComposerObserver: UIView, UITextPasteDelegate {
    var deliver: (([String]) -> Void)?
    private weak var field: UITextView?
    private var previous: UIPasteConfiguration?
    private var edit = ""
    private var moveCaret = false
    private var enabled = false
    private var room = ""
    private var generation = UUID()

    func update(room: String, editing: String, enabled: Bool) {
        if room != self.room || self.enabled != enabled { generation = UUID() }
        if editing != edit { moveCaret = !editing.isEmpty }
        self.room = room
        edit = editing
        self.enabled = enabled
        DispatchQueue.main.async { [weak self] in
            if let field = self?.field { self?.configure(field) }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        detach()
        guard window != nil else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(began(_:)),
                                               name: UITextView.textDidBeginEditingNotification, object: nil)
    }

    func detach() {
        generation = UUID()
        NotificationCenter.default.removeObserver(self)
        if let field, field.pasteDelegate === self {
            field.pasteConfiguration = previous
            field.pasteDelegate = nil
        }
        previous = nil
        field = nil
    }

    @objc private func began(_ note: Notification) {
        guard let editor = note.object as? UITextView, let window, editor.window === window,
              editor.accessibilityIdentifier == "composer" else { return }
        if field !== editor {
            if let field, field.pasteDelegate === self {
                field.pasteConfiguration = previous
                field.pasteDelegate = nil
            }
            field = editor
            previous = editor.pasteConfiguration
        }
        configure(editor)
    }

    private func configure(_ editor: UITextView) {
        if moveCaret && editor.isFirstResponder && editor.markedTextRange == nil {
            let end = editor.endOfDocument
            editor.selectedTextRange = editor.textRange(from: end, to: end)
            moveCaret = false
        }
        if enabled && editor.pasteDelegate == nil {
            editor.pasteDelegate = self
            editor.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.data.identifier])
        } else if !enabled && editor.pasteDelegate === self {
            editor.pasteConfiguration = previous
            editor.pasteDelegate = nil
        }
    }

    func textPasteConfigurationSupporting(_ control: UITextPasteConfigurationSupporting,
                                          transform item: UITextPasteItem) {
        let provider = item.itemProvider
        guard enabled, let field, field === control, field.isFirstResponder else {
            item.setDefaultResult()
            return
        }
        let kind = ComposerPaste(provider.registeredContentTypes)
        guard kind != .text else {
            item.setDefaultResult()
            return
        }
        item.setNoResult()
        // never dereference an untrusted file-url string. require an actual file representation.
        guard case let .attachment(type) = kind else { deliver?([]); return }
        let key = generation
        let file = ComposerPaste.fileName(provider.suggestedName, type: type)
        provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [weak self] url, _ in
            let path = url.flatMap { try? Self.adopt($0, file) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == key, self.window != nil else { return }
                self.deliver?(path.map { [$0] } ?? [])
            }
        }
    }

    // item providers revoke the source when the load callback returns.
    nonisolated private static func adopt(_ source: URL, _ file: String) throws -> String {
        let properties = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard source.isFileURL, properties.isRegularFile == true, properties.isSymbolicLink != true
        else { throw CocoaError(.fileReadNoPermission) }
        let name = "picked/" + UUID().uuidString
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try manager.copyItem(at: source, to: folder.appendingPathComponent(file))
        return "app:/tmp/" + name + "/" + file
    }
}

// bind the real laid-out dimensions and observe only unread rows while mounted.
// post events after the current layout transaction, never from inside a layout callback.
final class BoundsReader: ExactNativeInstance {
    private let reader = BoundsView()
    override var view: UIView { reader }

    init(_ props: [String: String], _ events: ExactNativeEvents) throws {
        super.init(events: events)
        reader.isUserInteractionEnabled = false
        reader.report = { [weak self] name, value in try? self?.events.event(name, [value]) }
        try setProps(props)
    }

    override func setProps(_ props: [String: String]) throws {
        reader.item = props["item"] ?? ""
    }

    override func destroy() {
        reader.report = nil
        reader.disconnect()
    }
}

private final class BoundsView: UIView {
    var report: ((String, Any) -> Void)?
    var item = "" { didSet { if oldValue != item { reconnect() } } }
    private var observed: NSKeyValueObservation?
    private weak var scroll: UIScrollView?
    private var height: CGFloat = -1
    private var queued = false
    private var exposed = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        reconnect()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        schedule()
    }

    func disconnect() {
        observed?.invalidate()
        observed = nil
        scroll = nil
        height = -1
        exposed = false
    }

    private func reconnect() {
        disconnect()
        guard window != nil else { return }
        if !item.isEmpty {
            var node = superview
            while let ancestor = node, !(ancestor is UIScrollView) { node = ancestor.superview }
            scroll = node as? UIScrollView
            observed = scroll?.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.schedule() }
            }
        }
        schedule()
    }

    private func schedule() {
        guard !queued, !exposed else { return }
        queued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.queued = false
            guard self.window != nil, !self.bounds.isEmpty else { return }
            if self.item.isEmpty {
                if self.height != self.bounds.height {
                    self.height = self.bounds.height
                    self.report?("measured", self.height)
                }
            } else if let scroll = self.scroll,
                      self.convert(self.bounds, to: scroll).intersects(scroll.bounds) {
                self.exposed = true
                self.observed?.invalidate()
                self.report?("exposed", self.item)
            }
        }
    }
}
