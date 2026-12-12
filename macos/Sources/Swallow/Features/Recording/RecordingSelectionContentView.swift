import AppKit

final class RecordingSelectionContentView: NSView {
    let backgroundView: CaptureBackgroundView
    let selectionView: RecordingSelectionView

    init(
        frame: NSRect,
        baseImage: CGImage,
        screen: NSScreen,
        audio: RecordingAudioOptions,
        coordinator: RecordingSelectionCoordinating?
    ) {
        backgroundView = CaptureBackgroundView(frame: frame, image: baseImage, screen: screen)
        selectionView = RecordingSelectionView(
            frame: frame,
            baseImage: baseImage,
            screen: screen,
            audio: audio,
            coordinator: coordinator
        )
        super.init(frame: frame)
        addSubview(backgroundView)
        addSubview(selectionView)
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        backgroundView.frame = bounds
        selectionView.frame = bounds
    }
}
