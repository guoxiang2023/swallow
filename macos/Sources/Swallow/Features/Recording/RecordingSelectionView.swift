import AppKit

@MainActor
protocol RecordingSelectionCoordinating: AnyObject {
    func recordingSelectionDidBegin(_ view: RecordingSelectionView)
    func recordingSelection(
        _ view: RecordingSelectionView,
        didRequestStart selection: CGRect,
        audio: RecordingAudioOptions
    )
    func recordingSelection(_ view: RecordingSelectionView, didChangeAudio audio: RecordingAudioOptions)
    func recordingSelectionDidRequestCancel(_ view: RecordingSelectionView)
    func recordingSelectionDidRequestAudio(_ view: RecordingSelectionView)
}

/// Frozen-screen overlay for choosing the recording rectangle.
final class RecordingSelectionView: NSView {

    weak var coordinator: RecordingSelectionCoordinating?
    let screen: NSScreen
    let baseImage: CGImage

    private let toolbar: RecordingToolbarView
    private var selection: CGRect?
    private var phase: CaptureOverlayPhase = .idle
    private var dragStart: CGPoint = .zero
    private var dragOriginalSelection: CGRect?
    private var resizeEdges: ResizeEdge = []
    private var isInactive = false
    private var toast: String?
    private var toastTimer: Timer?
    private(set) var isBusy = false

    var selectionRect: CGRect? { selection }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(
        frame frameRect: NSRect,
        baseImage: CGImage,
        screen: NSScreen,
        audio: RecordingAudioOptions,
        coordinator: RecordingSelectionCoordinating?
    ) {
        self.baseImage = baseImage
        self.screen = screen
        self.toolbar = RecordingToolbarView(audio: audio)
        self.coordinator = coordinator
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupToolbar()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupToolbar() {
        toolbar.isHidden = true
        addSubview(toolbar)
        toolbar.onStart = { [weak self] in self?.requestStart() }
        toolbar.onCancel = { [weak self] in
            guard let self else { return }
            self.coordinator?.recordingSelectionDidRequestCancel(self)
        }
        toolbar.onFullScreen = { [weak self] in self?.selectFullScreen() }
        toolbar.onAudio = { [weak self] in
            guard let self else { return }
            self.coordinator?.recordingSelectionDidRequestAudio(self)
        }
        toolbar.onAudioChanged = { [weak self] audio in
            guard let self else { return }
            self.coordinator?.recordingSelection(self, didChangeAudio: audio)
        }
    }

    func prepareForTest(selection: CGRect) {
        self.selection = selection
        self.phase = .editing
        positionToolbar()
        needsDisplay = true
    }

    func setInactive() {
        isInactive = true
        toolbar.isHidden = true
        needsDisplay = true
    }

    func setBusy(_ busy: Bool) {
        isBusy = busy
        toolbar.setBusy(busy)
    }

    func setMicrophoneEnabled(_ enabled: Bool) {
        toolbar.setMicrophoneEnabled(enabled)
    }

    func showToast(_ message: String) {
        toast = message
        needsDisplay = true
        toastTimer?.invalidate()
        let timer = Timer(timeInterval: 2.4, target: self, selector: #selector(clearToast), userInfo: nil, repeats: false)
        toastTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func clearToast() {
        toast = nil
        needsDisplay = true
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        if isInactive {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.62).cgColor)
            ctx.fill(bounds)
            OverlayChrome.drawPill("录制区域选择中 · 按 Esc 取消", centerX: bounds.midX, top: 44)
            return
        }

        if let selection {
            ctx.saveGState()
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.42).cgColor)
            ctx.addRect(bounds)
            ctx.addRect(selection)
            ctx.fillPath(using: .evenOdd)
            ctx.restoreGState()

            OverlayChrome.drawSelectionBorder(selection, in: ctx)
            OverlayChrome.drawSizeBadge(for: selection, label: "录制区域")
        } else {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.fill(bounds)
        }

        if selection == nil, phase == .idle {
            OverlayChrome.drawPill("拖动选择录制区域 · 回车全屏 · Esc 取消", centerX: bounds.midX, top: 44)
        }
        if let toast {
            OverlayChrome.drawPill(toast, centerX: bounds.midX, top: 96, fontSize: 12)
        }
    }

    override func layout() {
        super.layout()
        positionToolbar()
    }

    private func positionToolbar() {
        guard let selection, phase == .editing || phase == .moving || phase == .resizing, !isInactive else {
            toolbar.isHidden = true
            return
        }
        toolbar.isHidden = false
        let width = toolbar.preferredWidth
        let height = RecordingToolbarView.height
        var x = selection.midX - width / 2
        x = max(8, min(x, bounds.width - width - 8))
        var y = selection.maxY + 10
        if y + height > bounds.height - 8 {
            y = selection.minY - height - 10
        }
        if y < 8 {
            y = max(8, min(bounds.height - height - 8, selection.maxY + 10))
        }
        toolbar.frame = CGRect(x: x, y: y, width: width, height: height)
        toolbar.needsLayout = true
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        guard !isInactive, !isBusy else { return }
        window?.makeFirstResponder(self)
        let point = clampToBounds(convert(event.locationInWindow, from: nil))

        if let selection {
            if let edges = SelectionGeometry.edges(at: point, in: selection) {
                resizeEdges = edges
                dragStart = point
                dragOriginalSelection = selection
                phase = .resizing
                return
            }
            if selection.contains(point) {
                dragStart = point
                dragOriginalSelection = selection
                phase = .moving
                return
            }
            clearSelection()
        }

        coordinator?.recordingSelectionDidBegin(self)
        dragStart = point
        selection = CGRect(origin: point, size: .zero)
        phase = .selecting
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isInactive, !isBusy else { return }
        let point = clampToBounds(convert(event.locationInWindow, from: nil))

        switch phase {
        case .selecting:
            selection = CGRect(from: dragStart, to: point)
        case .moving:
            guard let original = dragOriginalSelection else { break }
            let delta = CGVector(dx: point.x - dragStart.x, dy: point.y - dragStart.y)
            selection = SelectionGeometry.moved(original, by: delta, within: bounds)
            positionToolbar()
        case .resizing:
            guard let original = dragOriginalSelection, !resizeEdges.isEmpty else { break }
            let delta = CGVector(dx: point.x - dragStart.x, dy: point.y - dragStart.y)
            selection = SelectionGeometry.resized(
                original,
                by: delta,
                edges: resizeEdges,
                within: bounds
            )
            positionToolbar()
        default:
            break
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard !isInactive, !isBusy else { return }
        switch phase {
        case .selecting:
            guard var rect = selection?.integral else {
                phase = .idle
                break
            }
            rect = rect.intersection(bounds)
            if rect.width < 8 || rect.height < 8 {
                clearSelection()
            } else {
                selection = rect
                phase = .editing
                coordinator?.recordingSelectionDidBegin(self)
                positionToolbar()
            }
        case .moving, .resizing:
            if let selection {
                self.selection = selection.integral.intersection(bounds)
            }
            phase = .editing
            positionToolbar()
        default:
            break
        }
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    private func clearSelection() {
        selection = nil
        phase = .idle
        toolbar.isHidden = true
        needsDisplay = true
    }

    private func clampToBounds(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(0, point.x), bounds.width),
            y: min(max(0, point.y), bounds.height)
        )
    }

    // MARK: - Actions

    private func requestStart() {
        guard !isBusy, let selection, selection.width >= 2, selection.height >= 2 else { return }
        coordinator?.recordingSelection(
            self,
            didRequestStart: selection,
            audio: toolbar.audioOptions
        )
    }

    private func selectFullScreen() {
        guard !isInactive, !isBusy else { return }
        coordinator?.recordingSelectionDidBegin(self)
        selection = bounds
        phase = .editing
        positionToolbar()
        needsDisplay = true
        window?.makeFirstResponder(self)
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.contains(.command) else {
            super.keyDown(with: event)
            return
        }

        switch event.keyCode {
        case 53:
            coordinator?.recordingSelectionDidRequestCancel(self)
        case 36, 76:
            if selection == nil {
                selectFullScreen()
            } else {
                requestStart()
            }
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "f":
                selectFullScreen()
            case "s":
                toolbar.toggleSystemAudio()
            case "m":
                toolbar.toggleMicrophone()
            case "a":
                coordinator?.recordingSelectionDidRequestAudio(self)
            default:
                super.keyDown(with: event)
            }
        }
    }

    override func cancelOperation(_ sender: Any?) {
        coordinator?.recordingSelectionDidRequestCancel(self)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    // MARK: - Cursors

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
        guard !isInactive, let selection, phase == .editing else { return }

        let tolerance: CGFloat = 6
        addCursorRect(selection, cursor: .openHand)
        addCursorRect(
            CGRect(x: selection.minX - tolerance, y: selection.minY, width: tolerance * 2, height: selection.height),
            cursor: .resizeLeftRight
        )
        addCursorRect(
            CGRect(x: selection.maxX - tolerance, y: selection.minY, width: tolerance * 2, height: selection.height),
            cursor: .resizeLeftRight
        )
        addCursorRect(
            CGRect(x: selection.minX, y: selection.minY - tolerance, width: selection.width, height: tolerance * 2),
            cursor: .resizeUpDown
        )
        addCursorRect(
            CGRect(x: selection.minX, y: selection.maxY - tolerance, width: selection.width, height: tolerance * 2),
            cursor: .resizeUpDown
        )
    }
}
