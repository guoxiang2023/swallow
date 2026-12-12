import AppKit

@MainActor
enum PinnedScreenshotPanels {
    private static var panels: [PinnedScreenshotPanel] = []

    static func show(
        shot: Shot,
        near globalRect: CGRect,
        screen: NSScreen,
        exporter: ShotExporting = ShotExporter()
    ) {
        let panel = PinnedScreenshotPanel(shot: shot, near: globalRect, screen: screen, exporter: exporter)
        panels.append(panel)
        panel.onClose = { [weak panel] in
            guard let panel else { return }
            panels.removeAll { $0 === panel }
        }
        panel.orderFrontRegardless()
    }
}

final class PinnedScreenshotPanel: NSPanel {
    var onClose: (@MainActor () -> Void)?

    init(shot: Shot, near globalRect: CGRect, screen: NSScreen, exporter: ShotExporting) {
        let visible = screen.visibleFrame
        let maxWidth = visible.width * 0.6
        let maxHeight = visible.height * 0.6
        let scale = min(1, maxWidth / max(1, shot.pointSize.width), maxHeight / max(1, shot.pointSize.height))
        let size = CGSize(
            width: max(40, shot.pointSize.width * scale),
            height: max(30, shot.pointSize.height * scale)
        )

        var x = globalRect.minX + 24
        var y = globalRect.minY - 24 - size.height
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        y = min(max(y, visible.minY + 8), visible.maxY - size.height - 8)

        super.init(
            contentRect: CGRect(origin: CGPoint(x: x, y: y), size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let pinView = PinnedScreenshotView(shot: shot, exporter: exporter, frame: CGRect(origin: .zero, size: size))
        pinView.onClose = { [weak self] in self?.close() }
        contentView = pinView
    }

    override var canBecomeKey: Bool { true }

    override func close() {
        onClose?()
        onClose = nil
        super.close()
    }
}

final class PinnedScreenshotView: NSView {
    var onClose: (@MainActor () -> Void)?
    private let shot: Shot
    private let exporter: ShotExporting
    private var dragStartMouse: NSPoint?
    private var dragStartOrigin: NSPoint?

    init(shot: Shot, exporter: ShotExporting, frame: NSRect) {
        self.shot = shot
        self.exporter = exporter
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        shot.nsImage.draw(in: bounds)
        NSColor.black.withAlphaComponent(0.22).setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        if event.clickCount == 2 {
            onClose?()
            return
        }
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startMouse = dragStartMouse, let startOrigin = dragStartOrigin else { return }
        let current = NSEvent.mouseLocation
        window?.setFrameOrigin(
            NSPoint(
                x: startOrigin.x + current.x - startMouse.x,
                y: startOrigin.y + current.y - startMouse.y
            )
        )
    }

    override func mouseUp(with event: NSEvent) {
        dragStartMouse = nil
        dragStartOrigin = nil
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let copy = NSMenuItem(title: "拷贝", action: #selector(copyImage), keyEquivalent: "")
        copy.target = self
        menu.addItem(copy)
        let save = NSMenuItem(title: "保存到截图文件夹", action: #selector(saveImage), keyEquivalent: "")
        save.target = self
        menu.addItem(save)
        menu.addItem(.separator())
        let close = NSMenuItem(title: "关闭", action: #selector(closePanel), keyEquivalent: "")
        close.target = self
        menu.addItem(close)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onClose?()
            return
        }
        super.keyDown(with: event)
    }

    @objc private func copyImage() {
        exporter.copyToPasteboard(shot)
    }

    @objc private func saveImage() {
        _ = exporter.save(shot)
    }

    @objc private func closePanel() {
        onClose?()
    }
}
