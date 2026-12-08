import AppKit
import CoreText

enum AnnotationRenderer {

    static let strokeColor = CGColor(srgbRed: 1.0, green: 0.23, blue: 0.18, alpha: 1.0)
    static let lineWidth: CGFloat = 2.0
    static let textFontSize: CGFloat = 16.0
    static let textTopPadding: CGFloat = 3.0
    static let mosaicBlockSize: CGFloat = 10.0

    /// Draws a CGImage upright into a context whose origin is the top-left corner.
    static func drawImageTopLeft(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    /// Draws text upright into a top-left-origin context.
    static func drawText(
        _ string: String,
        at point: CGPoint,
        fontSize: CGFloat,
        color: CGColor,
        topPadding: CGFloat = 0,
        in ctx: CGContext
    ) {
        guard let font = CTFontCreateUIFontForLanguage(.system, fontSize, nil) else { return }
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color
        ]
        guard let attributed = CFAttributedStringCreate(nil, string as CFString, attributes as CFDictionary) else { return }
        let line = CTLineCreateWithAttributedString(attributed)
        ctx.saveGState()
        ctx.translateBy(x: point.x, y: point.y + topPadding)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = CGPoint(x: 0, y: -CTFontGetAscent(font))
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    static func draw(
        _ annotation: Annotation,
        in ctx: CGContext,
        baseCrop: CGImage,
        selectionSize: CGSize
    ) {
        ctx.saveGState()
        ctx.setStrokeColor(strokeColor)
        ctx.setFillColor(strokeColor)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        switch annotation {
        case .rect(let rect):
            ctx.stroke(rect)
        case .ellipse(let rect):
            ctx.strokeEllipse(in: rect)
        case .arrow(let start, let end):
            drawArrow(from: start, to: end, in: ctx)
        case .pen(let points):
            guard let first = points.first else { break }
            ctx.beginPath()
            ctx.move(to: first)
            for point in points.dropFirst() {
                ctx.addLine(to: point)
            }
            ctx.strokePath()
        case .mosaic(let rect):
            drawMosaic(rect, baseCrop: baseCrop, selectionSize: selectionSize, in: ctx)
        case .text(let string, let point):
            drawText(
                string,
                at: point,
                fontSize: textFontSize,
                color: strokeColor,
                topPadding: textTopPadding,
                in: ctx
            )
        }
        ctx.restoreGState()
    }

    static func render(baseCrop: CGImage, annotations: [Annotation], pointSize: CGSize) -> CGImage? {
        guard pointSize.width > 0, pointSize.height > 0 else { return nil }
        let scale = CGFloat(baseCrop.width) / pointSize.width
        guard scale > 0 else { return nil }
        let pixelWidth = Int((pointSize.width * scale).rounded())
        let pixelHeight = Int((pointSize.height * scale).rounded())
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        guard let ctx = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .high
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

        // Turn the bitmap context into a top-left-origin point space.
        ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
        ctx.scaleBy(x: 1, y: -1)
        ctx.scaleBy(x: scale, y: scale)

        let target = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(pixelWidth) / scale,
            height: CGFloat(pixelHeight) / scale
        )
        drawImageTopLeft(baseCrop, in: target, ctx: ctx)
        ctx.clip(to: target)
        for annotation in annotations {
            draw(annotation, in: ctx, baseCrop: baseCrop, selectionSize: target.size)
        }
        return ctx.makeImage()
    }

    private static func drawArrow(from start: CGPoint, to end: CGPoint, in ctx: CGContext) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 2 else { return }
        let ux = dx / length
        let uy = dy / length
        let headLength = min(14, length * 0.6)
        let headWidth = headLength * 0.45
        let base = CGPoint(x: end.x - ux * headLength, y: end.y - uy * headLength)

        ctx.beginPath()
        ctx.move(to: start)
        ctx.addLine(to: CGPoint(x: base.x + ux * 2, y: base.y + uy * 2))
        ctx.strokePath()

        let nx = -uy
        let ny = ux
        ctx.beginPath()
        ctx.move(to: end)
        ctx.addLine(to: CGPoint(x: base.x + nx * headWidth, y: base.y + ny * headWidth))
        ctx.addLine(to: CGPoint(x: base.x - nx * headWidth, y: base.y - ny * headWidth))
        ctx.closePath()
        ctx.fillPath()
    }

    private static func drawMosaic(
        _ rect: CGRect,
        baseCrop: CGImage,
        selectionSize: CGSize,
        in ctx: CGContext
    ) {
        guard rect.width > 1, rect.height > 1 else { return }
        let scale = CGFloat(baseCrop.width) / max(selectionSize.width, 1)
        let sourceRect = CGRect(
            x: rect.minX * scale,
            y: rect.minY * scale,
            width: rect.width * scale,
            height: rect.height * scale
        ).integral.intersection(CGRect(x: 0, y: 0, width: baseCrop.width, height: baseCrop.height))
        guard sourceRect.width >= 1, sourceRect.height >= 1, let crop = baseCrop.cropping(to: sourceRect) else { return }

        let columns = max(1, Int((rect.width / mosaicBlockSize).rounded()))
        let rows = max(1, Int((rect.height / mosaicBlockSize).rounded()))
        guard let small = CGContext(
            data: nil,
            width: columns,
            height: rows,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        small.interpolationQuality = .medium
        small.translateBy(x: 0, y: CGFloat(rows))
        small.scaleBy(x: 1, y: -1)
        small.draw(crop, in: CGRect(x: 0, y: 0, width: columns, height: rows))
        guard let pixelated = small.makeImage() else { return }

        ctx.saveGState()
        ctx.interpolationQuality = .none
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(pixelated, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }
}
