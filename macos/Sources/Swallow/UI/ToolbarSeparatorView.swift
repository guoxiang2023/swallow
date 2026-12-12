import AppKit

/// The 1pt divider used inside dark floating toolbars.
final class ToolbarSeparatorView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.16).setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
    }
}
