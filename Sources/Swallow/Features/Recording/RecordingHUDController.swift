import AppKit

@MainActor
final class RecordingHUDController {
    private let panel = RecordingHUDPanel()
    private let hudView = RecordingHUDView()

    // Used by the headless HUD layout diagnostic; no effect on normal runs.
    var diagnosticPanel: NSPanel { panel }
    var diagnosticHUDView: RecordingHUDView { hudView }

    private var startedAt: Date?
    private var currentScreen: NSScreen?
    private var timer: Timer?
    private var autoHideTimer: Timer?

    var onStop: (@MainActor () -> Void)?

    init() {
        panel.contentView = hudView
        hudView.onStop = { [weak self] in self?.onStop?() }
        hudView.onClose = { [weak self] in self?.hide() }
        hudView.onReveal = { url in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    func showRecording(startedAt: Date, audio: RecordingAudioOptions, on screen: NSScreen) {
        self.startedAt = startedAt
        self.currentScreen = screen
        autoHideTimer?.invalidate()
        hudView.setRecording(startedAt: startedAt, audio: audio)
        resizeAndPosition()
        panel.orderFrontRegardless()
        startTimer()
    }

    func showSaving() {
        timer?.invalidate()
        timer = nil
        let elapsed = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        hudView.setSaving(elapsed: elapsed)
        resizeAndPosition()
        panel.orderFrontRegardless()
    }

    func showCompleted(_ result: RecordingResult) {
        timer?.invalidate()
        timer = nil
        let elapsed = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        let duration = result.duration > 0.1 ? result.duration : elapsed
        hudView.setCompleted(duration: duration)
        hudView.setCompletedURL(result.url)
        resizeAndPosition()
        panel.orderFrontRegardless()
        scheduleAutoHide(after: 12)
    }

    func showFailure(_ message: String) {
        timer?.invalidate()
        timer = nil
        hudView.setFailed(message: message)
        resizeAndPosition()
        panel.orderFrontRegardless()
        scheduleAutoHide(after: 8)
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        startedAt = nil
        panel.orderOut(nil)
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.5, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func tick() {
        guard let startedAt else { return }
        hudView.updateElapsed(Date().timeIntervalSince(startedAt))
    }

    private func scheduleAutoHide(after interval: TimeInterval) {
        autoHideTimer?.invalidate()
        let timer = Timer(timeInterval: interval, target: self, selector: #selector(autoHide), userInfo: nil, repeats: false)
        autoHideTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func autoHide() {
        hide()
    }

    private func resizeAndPosition() {
        let size = hudView.preferredSize
        panel.setContentSize(size)
        hudView.frame = NSRect(origin: .zero, size: size)
        hudView.layoutSubtreeIfNeeded()

        guard let screen = currentScreen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.maxY - size.height - 16
        )
        panel.setFrameOrigin(origin)
    }
}

private final class RecordingHUDPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 44),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .floating
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

