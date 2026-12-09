import AppKit

/// The recording pill shown while capturing and after saving.
final class RecordingHUDView: NSView {

    var onStop: (@MainActor () -> Void)?
    var onReveal: (@MainActor (URL) -> Void)?
    var onClose: (@MainActor () -> Void)?

    private let stack = NSStackView()
    private let dotView = StatusDotView()
    private let spinner = NSProgressIndicator()
    private let titleLabel = NSTextField(labelWithString: "录制中")
    private let timerLabel = NSTextField(labelWithString: "00:00")
    private let audioStack = NSStackView()
    private let systemAudioIcon = NSImageView()
    private let microphoneIcon = NSImageView()
    private let stopButton = HUDStopButton()
    private let revealButton = RecordingPillButton(
        title: "显示",
        symbol: "folder",
        tooltip: "在 Finder 中显示",
        style: .normal
    )
    private let closeButton = ToolbarButton(symbol: "xmark", tooltip: "关闭")

    private var completedURL: URL?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.09, alpha: 0.95).cgColor
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        build()
        setRecording(startedAt: Date(), audio: .default)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var preferredSize: NSSize {
        // Do not use stack.fittingSize here: the stack is constrained to the
        // HUD's current width, so fittingSize can report that width and clip
        // the trailing stop button. Sum the visible arranged subviews instead.
        let visible = stack.arrangedSubviews.filter { !$0.isHidden }
        let contentWidth = visible.reduce(CGFloat.zero) { width, view in
            width + max(0, view.fittingSize.width)
        }
        let spacing = CGFloat(max(0, visible.count - 1)) * stack.spacing
        return NSSize(width: ceil(max(196, contentWidth + spacing + 22)), height: 44)
    }

    /// Recording-state stop button frame in this view's coordinates.
    var diagnosticStopButtonFrame: CGRect {
        stopButton.convert(stopButton.bounds, to: self)
    }

    func setRecording(startedAt: Date, audio: RecordingAudioOptions) {
        completedURL = nil
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1))
        titleLabel.stringValue = "录制中"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(0)
        stopButton.isHidden = false
        stopButton.isEnabled = true
        revealButton.isHidden = true
        closeButton.isHidden = true
        audioStack.isHidden = audio.isSilent
        systemAudioIcon.isHidden = !audio.systemAudio
        microphoneIcon.isHidden = !audio.microphone
        updateAudioAccessibility(audio)
        toolTip = nil
        needsLayout = true
    }

    func setSaving(elapsed: TimeInterval) {
        spinner.isHidden = false
        spinner.startAnimation(nil)
        dotView.isHidden = true
        titleLabel.stringValue = "正在保存…"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.9)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(elapsed)
        stopButton.isHidden = true
        revealButton.isHidden = true
        closeButton.isHidden = true
        audioStack.isHidden = true
        toolTip = nil
        needsLayout = true
    }

    func setCompleted(duration: TimeInterval) {
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 0.25, green: 0.78, blue: 0.45, alpha: 1))
        titleLabel.stringValue = "已保存"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = false
        timerLabel.stringValue = Self.format(duration)
        stopButton.isHidden = true
        revealButton.isHidden = false
        closeButton.isHidden = false
        audioStack.isHidden = true
        toolTip = nil
        needsLayout = true
    }

    func setFailed(message: String) {
        spinner.stopAnimation(nil)
        spinner.isHidden = true
        dotView.isHidden = false
        dotView.setColor(NSColor(srgbRed: 1, green: 0.62, blue: 0.10, alpha: 1))
        titleLabel.stringValue = "保存失败"
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        timerLabel.isHidden = true
        stopButton.isHidden = true
        revealButton.isHidden = true
        closeButton.isHidden = false
        audioStack.isHidden = true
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

    private func build() {
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 9
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        dotView.translatesAutoresizingMaskIntoConstraints = false
        dotView.widthAnchor.constraint(equalToConstant: 8).isActive = true
        dotView.heightAnchor.constraint(equalToConstant: 8).isActive = true

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.widthAnchor.constraint(equalToConstant: 14).isActive = true
        spinner.heightAnchor.constraint(equalToConstant: 14).isActive = true

        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.95)
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        timerLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        timerLabel.textColor = NSColor.white.withAlphaComponent(0.82)
        timerLabel.alignment = .right
        timerLabel.translatesAutoresizingMaskIntoConstraints = false
        timerLabel.widthAnchor.constraint(equalToConstant: 58).isActive = true
        timerLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        systemAudioIcon.image = Self.symbol("speaker.wave.2.fill", description: "系统声音已开启")
        microphoneIcon.image = Self.symbol("mic.fill", description: "麦克风已开启")
        for icon in [systemAudioIcon, microphoneIcon] {
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalToConstant: 13).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 13).isActive = true
            icon.contentTintColor = NSColor.white.withAlphaComponent(0.68)
        }
        audioStack.orientation = .horizontal
        audioStack.alignment = .centerY
        audioStack.spacing = 5
        audioStack.detachesHiddenViews = true
        audioStack.addArrangedSubview(systemAudioIcon)
        audioStack.addArrangedSubview(microphoneIcon)

        stopButton.isBordered = false
        stopButton.imagePosition = .imageOnly
        stopButton.image = Self.symbol("stop.fill", description: "停止录制")
        stopButton.contentTintColor = .white
        stopButton.wantsLayer = true
        stopButton.layer?.backgroundColor = NSColor(srgbRed: 0.92, green: 0.24, blue: 0.21, alpha: 1).cgColor
        stopButton.layer?.cornerRadius = 14
        stopButton.layer?.masksToBounds = true
        stopButton.target = self
        stopButton.action = #selector(stopRecording)
        stopButton.toolTip = "停止录制 (⌥⌘R)"
        stopButton.setAccessibilityLabel("停止录制")
        stopButton.translatesAutoresizingMaskIntoConstraints = false
        stopButton.widthAnchor.constraint(equalToConstant: 28).isActive = true
        stopButton.heightAnchor.constraint(equalToConstant: 28).isActive = true

        revealButton.target = self
        revealButton.action = #selector(revealRecording)
        revealButton.translatesAutoresizingMaskIntoConstraints = false
        revealButton.widthAnchor.constraint(equalToConstant: 64).isActive = true
        revealButton.heightAnchor.constraint(equalToConstant: 26).isActive = true

        closeButton.onClick = { [weak self] in self?.onClose?() }
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.widthAnchor.constraint(equalToConstant: 24).isActive = true
        closeButton.heightAnchor.constraint(equalToConstant: 24).isActive = true

        stack.addArrangedSubview(dotView)
        stack.addArrangedSubview(spinner)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(timerLabel)
        stack.addArrangedSubview(audioStack)
        stack.addArrangedSubview(stopButton)
        stack.addArrangedSubview(revealButton)
        stack.addArrangedSubview(closeButton)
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
