import AppKit

@MainActor
final class ScrollCaptureHUD: NSPanel {
    var onFinish: (() -> Void)?
    var onCancel: (() -> Void)?
    private let hudView: ScrollCaptureHUDView

    init(frame: CGRect) {
        hudView = ScrollCaptureHUDView(frame: CGRect(origin: .zero, size: frame.size))
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .none
        contentView = hudView
        hudView.onFinish = { [weak self] in self?.onFinish?() }
        hudView.onCancel = { [weak self] in self?.onCancel?() }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setStatus(_ text: String, warning: Bool) {
        hudView.setStatus(text, warning: warning)
    }

    func setFinishEnabled(_ enabled: Bool) {
        hudView.setFinishEnabled(enabled)
    }
}

@MainActor
private final class ScrollCaptureHUDView: NSView {
    var onFinish: (() -> Void)?
    var onCancel: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "长截图")
    private let statusLabel = NSTextField(labelWithString: "")
    private let finishButton = ToolbarButton(symbol: "checkmark", tooltip: "完成长截图", style: .primary)
    private let closeButton = ToolbarButton(symbol: "xmark", tooltip: "取消长截图")
    private let dot = NSView(frame: .zero)

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: 0.96).cgColor
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        layer?.masksToBounds = true

        dot.wantsLayer = true
        dot.layer?.backgroundColor = NSColor(srgbRed: 1.0, green: 0.27, blue: 0.23, alpha: 1).cgColor
        dot.layer?.cornerRadius = 3
        addSubview(dot)

        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .white
        addSubview(titleLabel)

        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = NSColor.white.withAlphaComponent(0.65)
        statusLabel.lineBreakMode = .byTruncatingTail
        addSubview(statusLabel)

        finishButton.onClick = { [weak self] in self?.onFinish?() }
        closeButton.onClick = { [weak self] in self?.onCancel?() }
        addSubview(finishButton)
        addSubview(closeButton)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let buttonSize: CGFloat = 28
        let right: CGFloat = 12
        let gap: CGFloat = 8
        let closeX = bounds.width - right - buttonSize
        let finishX = closeX - gap - buttonSize
        closeButton.frame = CGRect(x: closeX, y: (bounds.height - buttonSize) / 2, width: buttonSize, height: buttonSize)
        finishButton.frame = CGRect(x: finishX, y: (bounds.height - buttonSize) / 2, width: buttonSize, height: buttonSize)
        dot.frame = CGRect(x: 14, y: (bounds.height - 6) / 2, width: 6, height: 6)
        titleLabel.frame = CGRect(x: 28, y: 9, width: max(0, finishX - 38), height: 17)
        statusLabel.frame = CGRect(x: 28, y: 29, width: max(0, finishX - 38), height: 15)
    }

    func setStatus(_ text: String, warning: Bool) {
        statusLabel.stringValue = text
        statusLabel.textColor = warning
            ? NSColor(srgbRed: 1.0, green: 0.68, blue: 0.20, alpha: 1)
            : NSColor.white.withAlphaComponent(0.65)
    }

    func setFinishEnabled(_ enabled: Bool) {
        finishButton.isEnabled = enabled
        finishButton.alphaValue = enabled ? 1 : 0.4
    }
}
