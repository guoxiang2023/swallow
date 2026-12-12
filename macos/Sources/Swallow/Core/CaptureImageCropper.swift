import CoreGraphics

/// Maps point-space selections to pixel crops and composed screenshots.
enum CaptureImageCropper {
    static func crop(image: CGImage, bounds: CGSize, rect: CGRect) -> CGImage? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let clipped = rect.intersection(CGRect(origin: .zero, size: bounds))
        guard clipped.width > 0, clipped.height > 0 else { return nil }

        let scaleX = CGFloat(image.width) / bounds.width
        let scaleY = CGFloat(image.height) / bounds.height
        var pixelRect = CGRect(
            x: clipped.minX * scaleX,
            y: clipped.minY * scaleY,
            width: clipped.width * scaleX,
            height: clipped.height * scaleY
        ).integral
        pixelRect = pixelRect.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard pixelRect.width >= 1, pixelRect.height >= 1 else { return nil }
        return image.cropping(to: pixelRect)
    }

    static func renderShot(
        image: CGImage,
        bounds: CGRect,
        selection: CGRect,
        annotations: [Annotation]
    ) -> Shot? {
        let outputRect = selection.integral.intersection(bounds)
        guard outputRect.width >= 2, outputRect.height >= 2 else { return nil }
        guard let crop = crop(image: image, bounds: bounds.size, rect: outputRect) else { return nil }
        let pointSize = outputRect.size
        guard let rendered = AnnotationRenderer.render(
            baseCrop: crop,
            annotations: annotations,
            pointSize: pointSize
        ) else { return nil }
        return Shot(image: rendered, pointSize: pointSize)
    }
}
