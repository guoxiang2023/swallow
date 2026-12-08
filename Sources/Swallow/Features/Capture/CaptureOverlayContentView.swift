import AppKit

/// A static, layer-backed screenshot used as the base of the overlay.
/// Keeping the pixels in a CALayer means selection/drag redraws only the
/// transparent canvas above it, instead of re-drawing a full 5K screenshot
/// on every mouse event.
final class CaptureBackgroundView: NSView {
    init(frame: NSRect, image: CGImage, screen: NSScreen) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resize
        layer?.contents = image
        layer?.contentsScale = screen.backingScaleFactor
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        layer?.frame = bounds
    }
}

final class CaptureOverlayContentView: NSView {
    let backgroundView: CaptureBackgroundView
    let canvas: CaptureOverlayView

    init(
        frame: NSRect,
        baseImage: CGImage,
        screen: NSScreen,
        exporter: ShotExporting = ShotExporter(),
        textRecognizer: TextRecognizing = OCRService()
    ) {
        backgroundView = CaptureBackgroundView(frame: frame, image: baseImage, screen: screen)
        canvas = CaptureOverlayView(
            frame: frame,
            baseImage: baseImage,
            screen: screen,
            exporter: exporter,
            textRecognizer: textRecognizer
        )
        super.init(frame: frame)
        addSubview(backgroundView)
        addSubview(canvas)
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        backgroundView.frame = bounds
        canvas.frame = bounds
    }
}
