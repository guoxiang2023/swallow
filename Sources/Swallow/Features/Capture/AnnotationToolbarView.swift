import AppKit

final class AnnotationToolbarView: NSView {

    var onToolSelected: (@MainActor (Tool?) -> Void)?
    var onUndo: (@MainActor () -> Void)?
    var onLongShot: (@MainActor () -> Void)?
    var onPin: (@MainActor () -> Void)?
    var onOCR: (@MainActor () -> Void)?
    var onSave: (@MainActor () -> Void)?
    var onCopy: (@MainActor () -> Void)?
    var onClose: (@MainActor () -> Void)?

    static let height: CGFloat = 38
    private let padding: CGFloat = 6
    private let spacing: CGFloat = 3
    private let buttonSize: CGFloat = 28

    private struct Item {
        let view: NSView
        let width: CGFloat
        let height: CGFloat
    }

    private var items: [Item] = []
    private var toolButtons: [Tool: ToolbarButton] = [:]
    private var undoButton: ToolbarButton!

    var preferredWidth: CGFloat {
        let widths = items.reduce(CGFloat.zero) { $0 + $1.width }
        let spacings = CGFloat(max(0, items.count - 1)) * spacing
        return padding * 2 + widths + spacings
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: 0.95).cgColor
        layer?.cornerRadius = 9
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        var x = padding
        for item in items {
            let y = (bounds.height - item.height) / 2
            item.view.frame = NSRect(x: x, y: y, width: item.width, height: item.height)
            x += item.width + spacing
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    func setSelectedTool(_ tool: Tool?) {
        for (current, button) in toolButtons {
            button.isActiveTool = (current == tool)
        }
    }

    func setUndoEnabled(_ enabled: Bool) {
        undoButton.isEnabled = enabled
        undoButton.alphaValue = enabled ? 1.0 : 0.32
    }

    private func build() {
        for tool in Tool.allCases {
            let button = ToolbarButton(
                symbol: tool.symbolName,
                tooltip: tool.tooltip
            )
            button.onClick = { [weak self] in self?.onToolSelected?(tool) }
            toolButtons[tool] = button
            add(button, width: buttonSize, height: buttonSize)
        }

        addSeparator()

        let undo = ToolbarButton(symbol: "arrow.uturn.backward", tooltip: "撤销 (⌘Z)")
        undo.onClick = { [weak self] in self?.onUndo?() }
        undoButton = undo
        add(undo, width: buttonSize, height: buttonSize)
        setUndoEnabled(false)

        addSpacer()
        addSeparator()

        let longShot = ToolbarButton(symbol: "scroll", tooltip: "长截图（滚动截取）")
        longShot.onClick = { [weak self] in self?.onLongShot?() }
        add(longShot, width: buttonSize, height: buttonSize)

        let pin = ToolbarButton(symbol: "pin", tooltip: "贴图到屏幕")
        pin.onClick = { [weak self] in self?.onPin?() }
        add(pin, width: buttonSize, height: buttonSize)

        let ocr = ToolbarButton(symbol: "text.viewfinder", tooltip: "识别文字并复制")
        ocr.onClick = { [weak self] in self?.onOCR?() }
        add(ocr, width: buttonSize, height: buttonSize)

        let save = ToolbarButton(symbol: "square.and.arrow.down", tooltip: "保存 (⌘S)")
        save.onClick = { [weak self] in self?.onSave?() }
        add(save, width: buttonSize, height: buttonSize)

        let close = ToolbarButton(symbol: "xmark", tooltip: "取消 (Esc)")
        close.onClick = { [weak self] in self?.onClose?() }
        add(close, width: buttonSize, height: buttonSize)

        let confirm = ToolbarButton(symbol: "checkmark", tooltip: "复制并关闭 (⌘C / 双击)", style: .primary)
        confirm.onClick = { [weak self] in self?.onCopy?() }
        add(confirm, width: 30, height: buttonSize)
    }

    private func add(_ view: NSView, width: CGFloat, height: CGFloat) {
        addSubview(view)
        items.append(Item(view: view, width: width, height: height))
    }

    private func addSeparator() {
        let separator = SeparatorView(frame: .zero)
        addSubview(separator)
        items.append(Item(view: separator, width: 1, height: 18))
    }

    private func addSpacer() {
        let spacer = NSView(frame: .zero)
        addSubview(spacer)
        items.append(Item(view: spacer, width: 4, height: 1))
    }
}

private final class SeparatorView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.16).setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
    }
}
