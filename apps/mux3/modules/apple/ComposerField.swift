import SwiftUI
import UniformTypeIdentifiers

// the native edit menu and keyboard hand us providers only when the user pastes.
struct ComposerField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let maxLines: Int
    let pasteAttachment: ((NSItemProvider) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let field = MessageEditor()
        field.delegate = context.coordinator
        field.pasteDelegate = context.coordinator
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.textContainerInset = .zero
        field.textContainer.lineFragmentPadding = 0
        field.backgroundColor = .clear
        field.accessibilityLabel = "Message"
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextView, context: Context) {
        context.coordinator.parent = self
        if field.text != text && field.markedTextRange == nil { field.text = text }
        if (field.pasteConfiguration != nil) != (pasteAttachment != nil) {
            field.pasteConfiguration = pasteAttachment == nil ? nil :
                UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.data.identifier])
        }
        if focused && !field.isFirstResponder { field.becomeFirstResponder() }
        if !focused && field.isFirstResponder { field.resignFirstResponder() }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, let font = uiView.font else { return nil }
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        // body uses positive leading at normal sizes and negative leading at the largest sizes.
        let spacing = font.lineHeight + font.leading
        let limit = ceil(spacing * CGFloat(maxLines) - min(0, font.leading))
        return CGSize(width: width, height: min(height, limit))
    }

    final class Coordinator: NSObject, UITextViewDelegate, UITextPasteDelegate {
        var parent: ComposerField
        init(_ parent: ComposerField) { self.parent = parent }

        func textViewDidChange(_ view: UITextView) { parent.text = view.text }
        func textViewDidBeginEditing(_ view: UITextView) { parent.focused = true }
        func textViewDidEndEditing(_ view: UITextView) { parent.focused = false }

        func textPasteConfigurationSupporting(_ control: UITextPasteConfigurationSupporting,
                                              transform item: UITextPasteItem) {
            guard let attach = parent.pasteAttachment,
                  ComposerPaste(item.itemProvider.registeredContentTypes) != .text else {
                item.setDefaultResult()
                return
            }
            attach(item.itemProvider)
            item.setNoResult()
        }
    }
}

private final class MessageEditor: UITextView {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // a plain text view hides paste for files even with a paste delegate.
        // only look at advertised formats when deciding whether to show the menu item.
        if action == #selector(paste(_:)), isEditable, pasteConfiguration != nil,
           ComposerPaste(UIPasteboard.general.types.compactMap { UTType($0) }) != .text {
            return true
        }
        return super.canPerformAction(action, withSender: sender)
    }
}
