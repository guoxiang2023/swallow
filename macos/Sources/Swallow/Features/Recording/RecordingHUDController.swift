import AppKit

@MainActor
final class RecordingHUDController {
    private let panel = RecordingHUDPanel()
    private let hudView = RecordingHUDView()

    // Used by the headless HUD layout diagnostic; no effect on normal runs.
    var diagnosticPanel: NSPanel { panel }
    var diagnosticHUDView: RecordingHUDView { hudView }

    private var timer: Timer?
    private var autoHideTimer: Timer?
    private var elapsed: TimeInterval = 0
    private var lastTick: Date?
    private var paused = false

    var onStop: (@MainActor () -> Void)?
    var onPause: (@MainActor () -> Void)?

    init() {
        panel.contentView = hudView
        hudView.onStop = { [weak self] in self?.onStop?() }
        hudView.onPause = { [weak self] in self?.onPause?() }
        hudView.onClose = { [weak self] in self?.hide() }
        hudView.onReveal = { url in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    func showRecording(startedAt: Date, audio: RecordingAudioOptions, on screen: NSScreen) {
        resetTimer(startedAt: startedAt)
        hudView.setRecording(startedAt: startedAt, audio: audio)
        resizeAndPosition(on: screen)
        panel.orderFrontRegardless()
        startTimer()
    }

    func showAudioRecording(startedAt: Date, on screen: NSScreen) {
        resetTimer(startedAt: startedAt)
        hudView.setAudioRecording(startedAt: startedAt)
        resizeAndPosition(on: screen)
        panel.orderFrontRegardless()
        startTimer()
    }

    func setPaused(_ paused: Bool) {
        guard self.paused != paused else { return }
        if paused {
            updateElapsedBeforePause()
            lastTick = nil
        } else {
            lastTick = Date()
        }
        self.paused = paused
        hudView.setPaused(paused)
        resizeAndPosition(on: currentScreen)
    }

    func updateAudioLevel(_ level: Float) {
        hudView.updateAudioLevel(level)
    }

    func showSaving() {
        updateElapsedBeforePause()
        timer?.invalidate()
        timer = nil
        hudView.setSaving(elapsed: elapsed)
        resizeAndPosition(on: currentScreen)
        panel.orderFrontRegardless()
    }

    func showCompleted(_ result: RecordingResult) {
        timer?.invalidate()
        timer = nil
        let duration = result.duration > 0.1 ? result.duration : elapsed
        hudView.setCompleted(duration: duration)
        hudView.setCompletedURL(result.url)
        resizeAndPosition(on: currentScreen)
        panel.orderFrontRegardless()
        scheduleAutoHide(after: 12)
    }

    func showFailure(_ message: String) {
        timer?.invalidate()
        timer = nil
        hudView.setFailed(message: message)
        resizeAndPosition(on: currentScreen)
        panel.orderFrontRegardless()
        scheduleAutoHide(after: 8)
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        elapsed = 0
        lastTick = nil
        paused = false
        panel.orderOut(nil)
    }

    private var currentScreen: NSScreen?

    private func resetTimer(startedAt: Date) {
        timer?.invalidate()
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        elapsed = 0
        lastTick = startedAt
        paused = false
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.2, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func tick() {
        guard !paused else { return }
        let now = Date()
        if let lastTick {
            elapsed += now.timeIntervalSince(lastTick)
        }
        lastTick = now
        hudView.updateElapsed(elapsed)
    }

    private func updateElapsedBeforePause() {
        guard !paused, let lastTick else { return }
        let now = Date()
        elapsed += now.timeIntervalSince(lastTick)
        self.lastTick = now
        hudView.updateElapsed(elapsed)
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

    private func resizeAndPosition(on screen: NSScreen?) {
        currentScreen = screen ?? currentScreen
        hudView.needsLayout = true
        hudView.layoutSubtreeIfNeeded()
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
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 48),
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
