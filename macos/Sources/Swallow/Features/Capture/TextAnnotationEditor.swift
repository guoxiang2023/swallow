import AppKit

@MainActor
/// Owns the inline text field used by the text annotation tool.
final class TextAnnotationEditor: NSObject, NSTextFieldDelegate {
    var onCommit: ((String, CGPoint) -> Void)?
    var onFinish: (() -> Void)?

    private weak var container: NSView?
    private var field: NSTextField?
    private var localOrigin: CGPoint = .zero

    var isEditing: Bool { field != nil }

    func begin(at point: CGPoint, localOrigin: CGPoint, maxWidth: CGFloat, in container: NSView) {
        commit()

        self.container = container
        self.localOrigin = localOrigin

        let font = NSFont.systemFont(ofSize: AnnotationStyle.textFontSize)
        let height = ceil(font.ascender - font.descender) + 6
        let width = min(240, max(60, maxWidth))
        let field = NSTextField(frame: CGRect(x: point.x, y: point.y, width: width, height: height))
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = font
        field.textColor = AnnotationStyle.color
        field.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.delegate = self
        field.target = self
        field.action = #selector(commitAction)
        container.addSubview(field)
        self.field = field
        container.window?.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
    }

    @objc private func commitAction() {
        commit()
    }

    func commit() {
        guard let field else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let origin = localOrigin
        finish(field)
        if !text.isEmpty {
            onCommit?(text, origin)
        }
        onFinish?()
    }

    func cancel() {
        guard let field else { return }
        finish(field)
        onFinish?()
    }

    private func finish(_ field: NSTextField) {
        field.delegate = nil
        field.target = nil
        field.removeFromSuperview()
        self.field = nil
        self.container = nil
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        if field != nil {
            commit()
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancel()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commit()
            return true
        }
        return false
    }
}
