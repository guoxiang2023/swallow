import AppKit

@MainActor
final class ScrollCapturePreviewWindow: NSWindowController, NSWindowDelegate {
    private static var active: [ScrollCapturePreviewWindow] = []
    private let previewView: ScrollCapturePreviewView

    static func show(shot: LongShot, exporter: ShotExporting = ShotExporter()) {
        let controller = ScrollCapturePreviewWindow(shot: shot, exporter: exporter)
        active.append(controller)
        controller.showWindow(nil)
        NSApp.activate()
        controller.window?.makeKeyAndOrderFront(nil)
    }

    init(shot: LongShot, exporter: ShotExporting = ShotExporter()) {
        let pointSize = shot.pointSize
        let contentWidth = min(920, max(520, pointSize.width))
        let contentHeight = min(760, max(420, pointSize.height * contentWidth / max(1, pointSize.width)))
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: contentWidth, height: contentHeight),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "长截图"
        window.isReleasedWhenClosed = false
        window.minSize = CGSize(width: 520, height: 360)
        window.collectionBehavior = [.fullScreenAuxiliary]
        previewView = ScrollCapturePreviewView(shot: shot, exporter: exporter)
        window.contentView = previewView
        super.init(window: window)
        window.delegate = self
        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let width = min(window.frame.width, visible.width - 80)
            let height = min(window.frame.height, visible.height - 80)
            window.setContentSize(CGSize(width: max(520, width), height: max(360, height)))
        }
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        Self.active.removeAll { $0 === self }
    }
}

@MainActor
final class ScrollCapturePreviewView: NSView {
    private let shot: LongShot
    private let exporter: ShotExporting
    private lazy var shotObject = Shot(image: shot.image, pointSize: shot.pointSize)
    private let scrollView = NSScrollView(frame: .zero)
    private let documentView = FlippedDocumentView(frame: .zero)
    private let imageView = NSImageView(frame: .zero)
    private let dimensionLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let warningLabel = NSTextField(labelWithString: "")
    private let copyButton = NSButton(title: "复制", target: nil, action: nil)
    private let saveButton = NSButton(title: "保存", target: nil, action: nil)

    private let horizontalPadding: CGFloat = 16
    private let buttonWidth: CGFloat = 64
    private let buttonGap: CGFloat = 8
    private var didScrollToTop = false

    override var isFlipped: Bool { true }

    init(shot: LongShot, exporter: ShotExporting = ShotExporter()) {
        self.shot = shot
        self.exporter = exporter
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let image = shot.image
        dimensionLabel.stringValue = "\(image.width) × \(image.height) px"
        dimensionLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        dimensionLabel.textColor = .labelColor
        addSubview(dimensionLabel)

        statusLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        addSubview(statusLabel)

        warningLabel.font = NSFont.systemFont(ofSize: 11)
        warningLabel.textColor = NSColor(srgbRed: 0.92, green: 0.55, blue: 0.10, alpha: 1)
        warningLabel.lineBreakMode = .byTruncatingTail
        warningLabel.stringValue = shot.warning ?? ""
        warningLabel.isHidden = shot.warning == nil
        addSubview(warningLabel)

        styleButton(copyButton, action: #selector(copyShot))
        copyButton.keyEquivalent = "c"
        copyButton.keyEquivalentModifierMask = .command
        addSubview(copyButton)

        styleButton(saveButton, action: #selector(saveShot))
        saveButton.keyEquivalent = "s"
        saveButton.keyEquivalentModifierMask = .command
        addSubview(saveButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.horizontalScrollElasticity = .none
        scrollView.documentView = documentView
        addSubview(scrollView)

        imageView.image = NSImage(cgImage: shot.image, size: shot.pointSize)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignTop
        imageView.animates = false
        documentView.addSubview(imageView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let headerHeight: CGFloat = warningLabel.isHidden ? 50 : 70
        let right = bounds.width - horizontalPadding
        saveButton.frame = CGRect(x: right - buttonWidth, y: 11, width: buttonWidth, height: 28)
        copyButton.frame = CGRect(x: saveButton.frame.minX - buttonGap - buttonWidth, y: 11, width: buttonWidth, height: 28)

        let textWidth = max(80, copyButton.frame.minX - horizontalPadding - 12)
        dimensionLabel.frame = CGRect(x: horizontalPadding, y: 9, width: min(220, textWidth), height: 18)
        statusLabel.frame = CGRect(x: horizontalPadding + min(220, textWidth) + 10, y: 9, width: max(0, textWidth - min(220, textWidth) - 10), height: 18)
        warningLabel.frame = CGRect(x: horizontalPadding, y: 34, width: textWidth, height: 16)

        scrollView.frame = CGRect(x: 0, y: headerHeight, width: bounds.width, height: max(0, bounds.height - headerHeight))
        updateDocument()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let headerHeight: CGFloat = warningLabel.isHidden ? 50 : 70
        NSColor.controlBackgroundColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: headerHeight).fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: headerHeight - 1, width: bounds.width, height: 1).fill()
    }

    private func updateDocument() {
        let availableWidth = max(100, scrollView.contentSize.width)
        let pointWidth = max(1, shot.pointSize.width)
        let imageHeight = shot.pointSize.height * availableWidth / pointWidth
        let height = max(availableWidth * 0.2, imageHeight)
        documentView.frame = CGRect(x: 0, y: 0, width: availableWidth, height: height)
        imageView.frame = CGRect(x: 0, y: 0, width: availableWidth, height: height)
        if !didScrollToTop {
            didScrollToTop = true
            scrollView.contentView.scroll(to: .zero)
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    private func styleButton(_ button: NSButton, action: Selector) {
        button.bezelStyle = .rounded
        button.controlSize = .regular
        button.target = self
        button.action = action
    }

    @objc private func copyShot() {
        exporter.copyToPasteboard(shotObject)
        showStatus("已复制到剪贴板", color: NSColor(srgbRed: 0.12, green: 0.62, blue: 0.32, alpha: 1))
    }

    @objc private func saveShot() {
        if let url = exporter.save(shotObject) {
            showStatus("已保存到 Pictures/Swallow/\(url.lastPathComponent)", color: NSColor(srgbRed: 0.12, green: 0.62, blue: 0.32, alpha: 1))
        } else {
            showStatus("保存失败", color: NSColor.systemRed)
        }
    }

    private func showStatus(_ text: String, color: NSColor) {
        statusLabel.stringValue = text
        statusLabel.textColor = color
    }
}

private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool { true }
}
