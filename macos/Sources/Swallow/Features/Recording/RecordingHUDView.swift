import AppKit

/// The recording pill shown while capturing and after saving.
final class RecordingHUDView: NSView {

    var onStop: (@MainActor () -> Void)?
    var onPause: (@MainActor () -> Void)?
    var onReveal: (@MainActor (URL) -> Void)?
    var onClose: (@MainActor () -> Void)?

    private enum Mode {
        case recording
        case audioRecording
        case saving
        case completed
        case failed
    }

    private struct Item {
        let view: NSView
        let width: CGFloat
        let height: CGFloat
    }

    private let dotView = StatusDotView()
    private let spinner = NSProgressIndicator()
    private let titleLabel = NSTextField(labelWithString: "录制中")
    private let timerLabel = NSTextField(labelWithString: "00:00")
    private let systemAudioIcon = NSImageView()
    private let microphoneIcon = NSImageView()
    private let waveform = AudioWaveformView()
    private let pauseButton = HUDIconButton(
        symbol: "pause.fill",
        tooltip: "暂停录制"
    )
    private let stopButton = HUDStopButton()
    private let revealButton = RecordingPillButton(
        title: "显示",
        symbol: "folder",
        tooltip: "在 Finder 中显示",
        style: .normal
    )
    private let closeButton = ToolbarButton(symbol: "xmark", tooltip: "关闭")

    private var mode: Mode = .recording
    private var paused = false
    private var completedURL: URL?

    private let sidePadding: CGFloat = 12
    private let spacing: CGFloat = 8
    private let contentHeight: CGFloat = 48

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.09, alpha: 0.95).cgColor
        layer?.cornerRadius = 14
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        build()
        setRecording(startedAt: Date(), audio: .default)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var preferredSize: NSSize {
        let items = visibleItems
        let contentWidth = items.reduce(CGFloat.zero) { $0 + $1.width }
        let gaps = CGFloat(max(0, items.count - 1)) * spacing
        return NSSize(
            width: ceil(max(196, sidePadding * 2 + contentWidth + gaps)),
            height: contentHeight
        )
    }

    /// Recording-state stop button frame in this view's coordinates.
    var diagnosticStopButtonFrame: CGRect {
        stopButton.convert(stopButton.bounds, to: self)
    }

    func setRecording(startedAt: Date, audio: RecordingAudioOptions) {
        mode = .recording
        paused = false
        completedURL = nil
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1))
        titleLabel.stringValue = "录制中"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(0)
        systemAudioIcon.isHidden = !audio.systemAudio
        microphoneIcon.isHidden = !audio.microphone
        waveform.isHidden = true
        pauseButton.isHidden = false
        pauseButton.setSymbol("pause.fill", tooltip: "暂停录制")
        stopButton.isHidden = false
        stopButton.isEnabled = true
        revealButton.isHidden = true
        closeButton.isHidden = true
        updateAudioAccessibility(audio)
        toolTip = nil
        needsLayout = true
    }

    func setAudioRecording(startedAt: Date) {
        mode = .audioRecording
        paused = false
        completedURL = nil
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1))
        titleLabel.stringValue = "录音中"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(0)
        systemAudioIcon.isHidden = true
        microphoneIcon.isHidden = true
        waveform.reset()
        waveform.isHidden = false
        pauseButton.isHidden = false
        pauseButton.setSymbol("pause.fill", tooltip: "暂停录音")
        stopButton.isHidden = false
        stopButton.isEnabled = true
        revealButton.isHidden = true
        closeButton.isHidden = true
        toolTip = "麦克风录音，实时显示输入电平"
        needsLayout = true
    }

    func setPaused(_ paused: Bool) {
        guard mode == .recording || mode == .audioRecording else { return }
        self.paused = paused
        let isAudio = mode == .audioRecording
        if paused {
            titleLabel.stringValue = isAudio ? "录音已暂停" : "已暂停"
            dotView.setColor(NSColor(srgbRed: 1, green: 0.62, blue: 0.10, alpha: 1))
            pauseButton.setSymbol("play.fill", tooltip: isAudio ? "继续录音" : "继续录制")
            waveform.setPaused(true)
        } else {
            titleLabel.stringValue = isAudio ? "录音中" : "录制中"
            dotView.setColor(NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1))
            pauseButton.setSymbol("pause.fill", tooltip: isAudio ? "暂停录音" : "暂停录制")
            waveform.setPaused(false)
        }
        needsLayout = true
    }

    func updateAudioLevel(_ level: Float) {
        guard mode == .audioRecording, !paused else { return }
        waveform.addLevel(level)
    }

    func setSaving(elapsed: TimeInterval) {
        mode = .saving
        spinner.isHidden = false
        spinner.startAnimation(nil)
        dotView.isHidden = true
        titleLabel.stringValue = "正在保存…"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.9)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(elapsed)
        systemAudioIcon.isHidden = true
        microphoneIcon.isHidden = true
        waveform.isHidden = true
        pauseButton.isHidden = true
        stopButton.isHidden = true
        revealButton.isHidden = true
        closeButton.isHidden = true
        toolTip = nil
        needsLayout = true
    }

    func setCompleted(duration: TimeInterval) {
        mode = .completed
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 0.25, green: 0.78, blue: 0.45, alpha: 1))
        titleLabel.stringValue = "已保存"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(duration)
        systemAudioIcon.isHidden = true
        microphoneIcon.isHidden = true
        waveform.isHidden = true
        pauseButton.isHidden = true
        stopButton.isHidden = true
        revealButton.isHidden = false
        closeButton.isHidden = false
        toolTip = nil
        needsLayout = true
    }

    func setFailed(message: String) {
        mode = .failed
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 1, green: 0.62, blue: 0.10, alpha: 1))
        titleLabel.stringValue = "保存失败"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = true
        systemAudioIcon.isHidden = true
        microphoneIcon.isHidden = true
        waveform.isHidden = true
        pauseButton.isHidden = true
        stopButton.isHidden = true
        revealButton.isHidden = true
        closeButton.isHidden = false
        toolTip = message
        needsLayout = true
    }

    func updateElapsed(_ elapsed: TimeInterval) {
        guard !timerLabel.isHidden else { return }
        timerLabel.stringValue = Self.format(elapsed)
    }

    func setCompletedURL(_ url: URL) {
        completedURL = url
    }

    private var visibleItems: [Item] {
        var items: [Item] = []
        if !dotView.isHidden { items.append(Item(view: dotView, width: 8, height: 8)) }
        if !spinner.isHidden { items.append(Item(view: spinner, width: 14, height: 14)) }
        if !titleLabel.isHidden {
            let titleWidth = ceil(titleLabel.sizeThatFits(NSSize(width: 1_000, height: 24)).width)
            items.append(Item(view: titleLabel, width: max(24, titleWidth), height: 20))
        }
        if !timerLabel.isHidden { items.append(Item(view: timerLabel, width: 58, height: 18)) }
        if !systemAudioIcon.isHidden { items.append(Item(view: systemAudioIcon, width: 13, height: 13)) }
        if !microphoneIcon.isHidden { items.append(Item(view: microphoneIcon, width: 13, height: 13)) }
        if !waveform.isHidden { items.append(Item(view: waveform, width: 140, height: 28)) }
        if !pauseButton.isHidden { items.append(Item(view: pauseButton, width: 30, height: 30)) }
        if !stopButton.isHidden { items.append(Item(view: stopButton, width: 30, height: 30)) }
        if !revealButton.isHidden { items.append(Item(view: revealButton, width: 64, height: 26)) }
        if !closeButton.isHidden { items.append(Item(view: closeButton, width: 24, height: 24)) }
        return items
    }

    override func layout() {
        super.layout()
        var x = sidePadding
        for item in visibleItems {
            item.view.frame = NSRect(
                x: x,
                y: (bounds.height - item.height) / 2,
                width: item.width,
                height: item.height
            )
            x += item.width + spacing
        }
    }

    private func build() {
        dotView.translatesAutoresizingMaskIntoConstraints = true
        dotView.frame = NSRect(x: 0, y: 0, width: 8, height: 8)
        dotView.wantsLayer = true
        addSubview(dotView)

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        addSubview(spinner)

        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        titleLabel.lineBreakMode = .byClipping
        addSubview(titleLabel)

        timerLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        timerLabel.textColor = NSColor.white.withAlphaComponent(0.82)
        timerLabel.alignment = .right
        addSubview(timerLabel)

        systemAudioIcon.image = Self.symbol("speaker.wave.2.fill", description: "系统声音已开启")
        microphoneIcon.image = Self.symbol("mic.fill", description: "麦克风已开启")
        for icon in [systemAudioIcon, microphoneIcon] {
            icon.imageScaling = .scaleProportionallyDown
            icon.contentTintColor = NSColor.white.withAlphaComponent(0.68)
            addSubview(icon)
        }

        waveform.isHidden = true
        addSubview(waveform)

        pauseButton.target = self
        pauseButton.action = #selector(togglePause)
        addSubview(pauseButton)

        stopButton.isBordered = false
        stopButton.imagePosition = .imageOnly
        stopButton.image = Self.symbol("stop.fill", description: "停止录制")
        stopButton.contentTintColor = .white
        stopButton.wantsLayer = true
        stopButton.layer?.backgroundColor = NSColor(srgbRed: 0.92, green: 0.24, blue: 0.21, alpha: 1).cgColor
        stopButton.layer?.cornerRadius = 15
        stopButton.layer?.masksToBounds = true
        stopButton.target = self
        stopButton.action = #selector(stopRecording)
        stopButton.toolTip = "停止录制"
        stopButton.setAccessibilityLabel("停止录制")
        addSubview(stopButton)

        revealButton.target = self
        revealButton.action = #selector(revealRecording)
        addSubview(revealButton)

        closeButton.onClick = { [weak self] in self?.onClose?() }
        addSubview(closeButton)
    }

    @objc private func togglePause() {
        onPause?()
    }

    @objc private func stopRecording() {
        onStop?()
    }

    @objc private func revealRecording() {
        guard let completedURL else { return }
        onReveal?(completedURL)
    }

    private func updateAudioAccessibility(_ audio: RecordingAudioOptions) {
        systemAudioIcon.toolTip = audio.systemAudio ? "系统声音已开启" : "系统声音已关闭"
        microphoneIcon.toolTip = audio.microphone ? "麦克风已开启" : "麦克风已关闭"
        systemAudioIcon.setAccessibilityLabel("系统声音\(audio.systemAudio ? "已开启" : "已关闭")")
        microphoneIcon.setAccessibilityLabel("麦克风\(audio.microphone ? "已开启" : "已关闭")")
    }

    private static func format(_ duration: TimeInterval) -> String {
        let seconds = max(0, Int(duration.rounded()))
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private static func symbol(_ name: String, description: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }
}

private final class StatusDotView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.backgroundColor = NSColor.systemRed.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setColor(_ color: NSColor) {
        layer?.backgroundColor = color.cgColor
    }
}

private final class HUDStopButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class HUDIconButton: NSButton {
    private var symbolName: String

    init(symbol: String, tooltip: String) {
        self.symbolName = symbol
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        focusRingType = .none
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        layer?.cornerRadius = 15
        layer?.masksToBounds = true
        contentTintColor = NSColor.white.withAlphaComponent(0.92)
        target = self
        action = #selector(handleClick)
        toolTip = tooltip
        setAccessibilityLabel(tooltip)
        updateSymbol()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func setSymbol(_ name: String, tooltip: String) {
        symbolName = name
        toolTip = tooltip
        setAccessibilityLabel(tooltip)
        updateSymbol()
    }

    private func updateSymbol() {
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        image = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
    }

    @objc private func handleClick() {
        // The owner wires the target/action externally.
    }
}

/// Rolling input-level bars for audio-only recording.
final class AudioWaveformView: NSView {
    private var levels: [CGFloat] = Array(repeating: 0, count: 44)
    private var paused = false

    override var isFlipped: Bool { true }

    func reset() {
        levels = Array(repeating: 0, count: 44)
        paused = false
        needsDisplay = true
    }

    func addLevel(_ level: Float) {
        let normalized = CGFloat(max(0, min(1, level)))
        levels.removeFirst()
        levels.append(normalized)
        needsDisplay = true
    }

    func setPaused(_ paused: Bool) {
        self.paused = paused
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let context = NSGraphicsContext.current?.cgContext
        context?.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
        context?.setLineWidth(1)
        let midY = bounds.midY
        context?.move(to: CGPoint(x: 0, y: midY))
        context?.addLine(to: CGPoint(x: bounds.maxX, y: midY))
        context?.strokePath()

        let count = max(1, levels.count)
        let gap: CGFloat = 2
        let barWidth = max(1, (bounds.width - CGFloat(count - 1) * gap) / CGFloat(count))
        let green = NSColor(srgbRed: 0.30, green: 0.86, blue: 0.52, alpha: 0.95)
        let amber = NSColor(srgbRed: 1, green: 0.65, blue: 0.18, alpha: 0.95)
        for (index, level) in levels.enumerated() {
            let height = max(1, level * bounds.height * (paused ? 0.25 : 1))
            let x = CGFloat(index) * (barWidth + gap)
            let rect = CGRect(x: x, y: midY - height / 2, width: barWidth, height: height)
            (level > 0.82 ? amber : green).setFill()
            NSBezierPath(roundedRect: rect, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
        }
    }
}
