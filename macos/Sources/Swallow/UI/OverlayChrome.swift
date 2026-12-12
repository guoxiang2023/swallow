import AppKit

/// Shared chrome for the screenshot and recording selection overlays.
enum OverlayChrome {
    static func drawPill(
        _ text: String,
        centerX: CGFloat,
        top: CGFloat,
        fontSize: CGFloat = 13
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95)
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let horizontal: CGFloat = 10
        let vertical: CGFloat = 6
        let rect = CGRect(
            x: centerX - textSize.width / 2 - horizontal,
            y: top,
            width: textSize.width + horizontal * 2,
            height: textSize.height + vertical * 2
        )
        NSColor(calibratedWhite: 0.08, alpha: 0.82).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()
        (text as NSString).draw(
            at: CGPoint(x: rect.minX + horizontal, y: rect.minY + vertical - 1),
            withAttributes: attributes
        )
    }

    static func drawSizeBadge(for rect: CGRect, label: String? = nil) {
        let size = "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded()))"
        let text = label.map { "\($0)  \(size)" } ?? size
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        var top = rect.minY - textSize.height - 6
        if top < 6 { top = rect.minY + 8 }
        let background = CGRect(
            x: rect.minX,
            y: top,
            width: textSize.width + 12,
            height: textSize.height + 5
        )
        NSColor(calibratedWhite: 0.08, alpha: 0.82).setFill()
        NSBezierPath(roundedRect: background, xRadius: 4, yRadius: 4).fill()
        (text as NSString).draw(
            at: CGPoint(x: background.minX + 6, y: background.minY + 2),
            withAttributes: attributes
        )
    }

    static func drawSelectionBorder(_ rect: CGRect, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(3)
        ctx.stroke(rect)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.95).cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(rect)

        let handle: CGFloat = 6
        let corners = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.maxX, y: rect.maxY)
        ]
        for corner in corners {
            let square = CGRect(
                x: corner.x - handle / 2,
                y: corner.y - handle / 2,
                width: handle,
                height: handle
            )
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(square)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(square)
        }
        ctx.restoreGState()
    }
}
