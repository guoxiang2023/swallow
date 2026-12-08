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
            OverlayChrome.drawPill("截图进行中 · 按 Esc 取消", centerX: state.bounds.midX, top: 44)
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

            OverlayChrome.drawSelectionBorder(selection, in: ctx)

            if state.phase == .selecting || state.phase == .resizing || state.phase == .moving {
                OverlayChrome.drawSizeBadge(for: selection)
            }
        } else {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.fill(state.bounds)
        }

        if state.phase == .idle {
            OverlayChrome.drawPill("拖动选择截图区域 · Esc 取消", centerX: state.bounds.midX, top: 44)
        }
        if let toast = state.toast {
            OverlayChrome.drawPill(toast, centerX: state.bounds.midX, top: 96)
        }
    }
}
