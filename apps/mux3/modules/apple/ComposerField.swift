import SwiftUI
import UniformTypeIdentifiers

// the native edit menu and keyboard hand us providers only when the user pastes.
struct ComposerField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let label: String
    let maxLines: Int
    let pasteAttachment: ((NSItemProvider) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let field = MessageEditor()
        field.delegate = context.coordinator
        field.pasteDelegate = context.coordinator
        field.font = bodyFont(context)
        field.textContainerInset = .zero
        field.textContainer.lineFragmentPadding = 0
        field.backgroundColor = .clear
        field.accessibilityIdentifier = "mux-composer"
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextView, context: Context) {
        context.coordinator.parent = self
        let font = bodyFont(context)
        if field.font != font { field.font = font }
        field.accessibilityLabel = label
        if field.text != text && field.markedTextRange == nil { field.text = text }
        if (field.pasteConfiguration != nil) != (pasteAttachment != nil) {
            field.pasteConfiguration = pasteAttachment == nil ? nil :
                UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.data.identifier])
        }
        if focused && !field.isFirstResponder { field.becomeFirstResponder() }
        if !focused && field.isFirstResponder { field.resignFirstResponder() }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let font = bodyFont(context)
        // layout can precede updateuiview when a multiline draft clears.
        let line = ceil(font.lineHeight + max(0, font.leading))
        if text.isEmpty { return CGSize(width: width, height: line) }
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        // body uses positive leading at normal sizes and negative leading at the largest sizes.
        let spacing = font.lineHeight + font.leading
        let limit = ceil(spacing * CGFloat(maxLines) - min(0, font.leading))
        return CGSize(width: width, height: max(line, min(height, limit)))
    }

    private func bodyFont(_ context: Context) -> UIFont {
        let category = UIContentSizeCategory(context.environment.dynamicTypeSize)
        return .preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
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
