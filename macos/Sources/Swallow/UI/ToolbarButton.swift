import AppKit

import AppKit

final class ToolbarButton: NSButton {
    enum Style {
        case normal
        case primary
    }

    var onClick: (@MainActor () -> Void)?
    var isActiveTool = false {
        didSet { needsDisplay = true }
    }

    private let style: Style
    private var hovered = false
    private var hoverTracking: NSTrackingArea?

    init(symbol: String, tooltip: String, style: Style = .normal) {
        self.style = style
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        title = ""
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(configuration)
        contentTintColor = .white
        toolTip = tooltip
        setAccessibilityLabel(tooltip)
        focusRingType = .none
        target = self
        action = #selector(handleClick)
        wantsLayer = true
        imageScaling = .scaleProportionallyDown
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleClick() {
        // A double-click must not toggle the tool back off: the first click
        // selects it, the second is ignored. A later single click still
        // deselects, which is how the selection becomes movable again.
        if let clickCount = NSApp.currentEvent?.clickCount, clickCount > 1 {
            return
        }
        onClick?()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        let background = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1),
            xRadius: style == .primary ? 7 : 6,
            yRadius: style == .primary ? 7 : 6
        )
        switch style {
        case .primary:
            let green = NSColor(srgbRed: 0.03, green: 0.75, blue: 0.38, alpha: 1)
            (hovered ? green.blended(withFraction: 0.12, of: .white) ?? green : green).setFill()
            background.fill()
        case .normal:
            if isActiveTool || hovered {
                NSColor.white.withAlphaComponent(isActiveTool ? 0.24 : 0.10).setFill()
                background.fill()
            }
        }
        super.draw(dirtyRect)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking {
            removeTrackingArea(hoverTracking)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }
}

