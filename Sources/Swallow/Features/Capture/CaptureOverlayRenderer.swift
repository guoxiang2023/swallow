import AppKit

struct CaptureOverlayRenderState {
    let bounds: CGRect
    let selection: CGRect?
    let annotations: [Annotation]
    let currentAnnotation: Annotation?
    let phase: CaptureOverlayPhase
    let isInactive: Bool
    let toast: String?
    let baseCrop: CGImage?
}

/// Draws the dimmed screen mask, selection chrome, annotations and hints.
struct CaptureOverlayRenderer {
    func draw(_ state: CaptureOverlayRenderState, in ctx: CGContext) {
        if state.isInactive {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.62).cgColor)
            ctx.fill(state.bounds)
            drawPill("截图进行中 · 按 Esc 取消", centerX: state.bounds.midX, top: 44)
            return
        }

        if let selection = state.selection {
            ctx.saveGState()
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.42).cgColor)
            ctx.addRect(state.bounds)
            ctx.addRect(selection)
            ctx.fillPath(using: .evenOdd)
            ctx.restoreGState()

            let hasAnnotations = !state.annotations.isEmpty || state.currentAnnotation != nil
            if hasAnnotations, let crop = state.baseCrop {
                ctx.saveGState()
                ctx.clip(to: selection)
                ctx.translateBy(x: selection.minX, y: selection.minY)
                for annotation in state.annotations {
                    AnnotationRenderer.draw(annotation, in: ctx, baseCrop: crop, selectionSize: selection.size)
                }
                if let current = state.currentAnnotation {
                    AnnotationRenderer.draw(current, in: ctx, baseCrop: crop, selectionSize: selection.size)
                }
                ctx.restoreGState()
            }

            drawSelectionBorder(selection, in: ctx)

            if state.phase == .selecting || state.phase == .resizing || state.phase == .moving {
                drawSizeBadge(for: selection)
            }
        } else {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.fill(state.bounds)
        }

        if state.phase == .idle {
            drawPill("拖动选择截图区域 · Esc 取消", centerX: state.bounds.midX, top: 44)
        }
        if let toast = state.toast {
            drawPill(toast, centerX: state.bounds.midX, top: 96)
        }
    }

    private func drawSelectionBorder(_ rect: CGRect, in ctx: CGContext) {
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

    private func drawSizeBadge(for rect: CGRect) {
        let text = "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded()))"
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

    private func drawPill(_ text: String, centerX: CGFloat, top: CGFloat) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13),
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
}
