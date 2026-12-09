import AppKit

/// Compact dark panel under the recording selection: audio sources, full screen,
/// cancel and start.
final class RecordingToolbarView: NSView {

    var onStart: (@MainActor () -> Void)?
    var onCancel: (@MainActor () -> Void)?
    var onFullScreen: (@MainActor () -> Void)?
    var onAudio: (@MainActor () -> Void)?
    var onAudioChanged: (@MainActor (RecordingAudioOptions) -> Void)?

    static let height: CGFloat = 46

    private(set) var audioOptions: RecordingAudioOptions
    private let padding: CGFloat = 8
    private let spacing: CGFloat = 6
    private let buttonHeight: CGFloat = 30

    private struct Item {
        let view: NSView
        let width: CGFloat
        let height: CGFloat
    }

    private var items: [Item] = []
    private var systemButton: RecordingPillButton!
    private var micButton: RecordingPillButton!
    private var fullScreenButton: RecordingPillButton!
    private var audioButton: RecordingPillButton!
    private var closeButton: ToolbarButton!
    private var startButton: RecordingPillButton!
    private var isBusy = false

    var preferredWidth: CGFloat {
        let widths = items.reduce(CGFloat.zero) { $0 + $1.width }
        let spacings = CGFloat(max(0, items.count - 1)) * spacing
        return padding * 2 + widths + spacings
    }

    init(audio: RecordingAudioOptions) {
        self.audioOptions = audio
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: 0.96).cgColor
        layer?.cornerRadius = 10
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        var x = padding
        for item in items {
            let y = (bounds.height - item.height) / 2
            item.view.frame = NSRect(x: x, y: y, width: item.width, height: item.height)
            x += item.width + spacing
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    func setBusy(_ busy: Bool) {
        isBusy = busy
        for item in items {
            item.view.alphaValue = busy ? 0.55 : 1
            (item.view as? NSControl)?.isEnabled = !busy
        }
    }

    func setMicrophoneEnabled(_ enabled: Bool) {
        audioOptions.microphone = enabled
        micButton.isOn = enabled
    }

    func toggleSystemAudio() {
        guard !isBusy else { return }
        audioOptions.systemAudio.toggle()
        systemButton.isOn = audioOptions.systemAudio
        onAudioChanged?(audioOptions)
    }

    func toggleMicrophone() {
        guard !isBusy else { return }
        audioOptions.microphone.toggle()
        micButton.isOn = audioOptions.microphone
        onAudioChanged?(audioOptions)
    }

    private func build() {
        systemButton = RecordingPillButton(
            title: "系统声音",
            symbol: "speaker.wave.2.fill",
            symbolOff: "speaker.slash.fill",
            tooltip: "系统声音",
            style: .toggle,
            isOn: audioOptions.systemAudio
        )
        systemButton.onClick = { [weak self] in self?.toggleSystemAudio() }
        add(systemButton, width: 96, height: buttonHeight)

        micButton = RecordingPillButton(
            title: "麦克风",
            symbol: "mic.fill",
            symbolOff: "mic.slash.fill",
            tooltip: "麦克风",
            style: .toggle,
            isOn: audioOptions.microphone
        )
        micButton.onClick = { [weak self] in self?.toggleMicrophone() }
        add(micButton, width: 82, height: buttonHeight)

        addSeparator()

        fullScreenButton = RecordingPillButton(
            title: "全屏",
            symbol: "arrow.up.left.and.arrow.down.right",
            tooltip: "选择整块屏幕",
            style: .normal
        )
        fullScreenButton.onClick = { [weak self] in self?.onFullScreen?() }
        add(fullScreenButton, width: 62, height: buttonHeight)

        audioButton = RecordingPillButton(
            title: "录音",
            symbol: "waveform",
            tooltip: "仅录音（麦克风）",
            style: .normal
        )
        audioButton.onClick = { [weak self] in self?.onAudio?() }
        add(audioButton, width: 62, height: buttonHeight)

        addSpacer()

        closeButton = ToolbarButton(symbol: "xmark", tooltip: "取消录制选择 (Esc)")
        closeButton.onClick = { [weak self] in self?.onCancel?() }
        add(closeButton, width: 28, height: 28)

        startButton = RecordingPillButton(
            title: "录制",
            symbol: "record.circle",
            tooltip: "开始录制 (↵)",
            style: .primary
        )
        startButton.onClick = { [weak self] in self?.onStart?() }
        add(startButton, width: 76, height: buttonHeight)
    }

    private func add(_ view: NSView, width: CGFloat, height: CGFloat) {
        addSubview(view)
        items.append(Item(view: view, width: width, height: height))
    }

    private func addSeparator() {
        let separator = ToolbarSeparatorView(frame: .zero)
        addSubview(separator)
        items.append(Item(view: separator, width: 1, height: 20))
    }

    private func addSpacer() {
        let spacer = NSView(frame: .zero)
        addSubview(spacer)
        items.append(Item(view: spacer, width: 4, height: 1))
    }
}

/// A dark pill button with an icon and a visible label. Toggle style shows a
/// slashed icon and dimmed text when off.
final class RecordingPillButton: NSButton {
    enum Style {
        case toggle
        case normal
        case primary
    }

    var onClick: (@MainActor () -> Void)?
    var isOn = false {
        didSet { updateAppearance() }
    }

    private let style: Style
    private let buttonTitle: String
    private let onSymbol: String
    private let offSymbol: String?
    private let baseTooltip: String
    private var hovered = false
    private var hoverTracking: NSTrackingArea?

    init(
        title: String,
        symbol: String,
        symbolOff: String? = nil,
        tooltip: String,
        style: Style,
        isOn: Bool = false
    ) {
        self.style = style
        self.buttonTitle = title
        self.onSymbol = symbol
        self.offSymbol = symbolOff
        self.baseTooltip = tooltip
        self.isOn = isOn
        super.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageLeading
        imageHugsTitle = true
        focusRingType = .none
        target = self
        action = #selector(handleClick)
        wantsLayer = true
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleClick() {
        onClick?()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        let background = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: 7,
            yRadius: 7
        )
        switch style {
        case .primary:
            let red = NSColor(srgbRed: 0.92, green: 0.24, blue: 0.21, alpha: 1)
            let fill = isHighlighted
                ? red.blended(withFraction: 0.16, of: .black) ?? red
                : (hovered ? red.blended(withFraction: 0.12, of: .white) ?? red : red)
            fill.setFill()
            background.fill()
        case .toggle:
            if isOn {
                NSColor.white.withAlphaComponent(hovered ? 0.24 : 0.18).setFill()
            } else {
                NSColor.white.withAlphaComponent(hovered ? 0.10 : 0.06).setFill()
            }
            background.fill()
        case .normal:
            if hovered {
                NSColor.white.withAlphaComponent(0.10).setFill()
                background.fill()
            }
        }
        super.draw(dirtyRect)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking {
            removeTrackingArea(hoverTracking)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    private func updateAppearance() {
        let symbol = (style == .toggle && !isOn) ? (offSymbol ?? onSymbol) : onSymbol
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: buttonTitle)?
            .withSymbolConfiguration(configuration)

        let color: NSColor
        switch style {
        case .primary:
            color = .white
        case .normal:
            color = NSColor.white.withAlphaComponent(0.88)
        case .toggle:
            color = isOn ? .white : NSColor.white.withAlphaComponent(0.55)
        }
        contentTintColor = color
        attributedTitle = NSAttributedString(
            string: buttonTitle,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: color
            ]
        )

        if style == .toggle {
            toolTip = isOn ? "\(buttonTitle)：已开启，点击关闭" : "\(buttonTitle)：已关闭，点击开启"
            setAccessibilityLabel("\(buttonTitle)，\(isOn ? "已开启" : "已关闭")")
        } else {
            toolTip = baseTooltip
            setAccessibilityLabel(baseTooltip)
        }
        needsDisplay = true
    }
}
