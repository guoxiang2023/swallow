import AppKit

@MainActor
/// Coordinates the overlay with the capture session owner.
protocol CaptureOverlayCoordinating: AnyObject {
    func overlayDidBeginSelection(_ view: CaptureOverlayView)
    func overlayDidRequestFinish(_ view: CaptureOverlayView)
    func overlay(_ view: CaptureOverlayView, pin shot: Shot, at globalRect: CGRect)
    func overlayDidRequestScrollCapture(_ view: CaptureOverlayView)
}

final class CaptureOverlayView: NSView {

    weak var coordinator: CaptureOverlayCoordinating?
    let screen: NSScreen
    let baseImage: CGImage

    private let toolbar = AnnotationToolbarView(frame: .zero)
    private let renderer = CaptureOverlayRenderer()
    private let textEditor = TextAnnotationEditor()
    private let exporter: ShotExporting
    private let textRecognizer: TextRecognizing
    private var selection: CGRect?
    private var annotations: [Annotation] = []
    private var tool: Tool?
    private var phase: CaptureOverlayPhase = .idle
    private var dragStart: CGPoint = .zero
    private var dragOriginalSelection: CGRect?
    private var resizeEdges: ResizeEdge = []
    private var currentAnnotation: Annotation?
    private var toast: String?
    private var toastTimer: Timer?
    private var isInactive = false

    var selectionRect: CGRect? { selection }

    /// The selected pixels from the frozen full-screen capture. This becomes
    /// the first frame of a scrolling capture, so the page top is never lost.
    var initialCrop: CGImage? {
        guard let selection else { return nil }
        return CaptureImageCropper.crop(image: baseImage, bounds: bounds.size, rect: selection)
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(
        frame frameRect: NSRect,
        baseImage: CGImage,
        screen: NSScreen,
        exporter: ShotExporting = ShotExporter(),
        textRecognizer: TextRecognizing = OCRService()
    ) {
        self.baseImage = baseImage
        self.screen = screen
        self.exporter = exporter
        self.textRecognizer = textRecognizer
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupToolbar()
        setupTextEditor()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupToolbar() {
        toolbar.isHidden = true
        addSubview(toolbar)
        toolbar.onToolSelected = { [weak self] selected in
            guard let self else { return }
            self.commitText()
            self.applyTool(self.tool == selected ? nil : selected)
        }
        toolbar.onUndo = { [weak self] in
            guard let self else { return }
            if self.textEditor.isEditing {
                self.textEditor.cancel()
            } else {
                self.undoLastAnnotation()
            }
            self.window?.makeFirstResponder(self)
        }
        toolbar.onLongShot = { [weak self] in
            guard let self else { return }
            self.commitText()
            guard self.selection != nil else { return }
            self.coordinator?.overlayDidRequestScrollCapture(self)
        }
        toolbar.onPin = { [weak self] in
            guard let self else { return }
            self.commitText()
            self.pinShot()
        }
        toolbar.onOCR = { [weak self] in
            guard let self else { return }
            self.commitText()
            self.recognizeText()
        }
        toolbar.onSave = { [weak self] in
            guard let self else { return }
            self.commitText()
            self.saveAndClose()
        }
        toolbar.onCopy = { [weak self] in
            guard let self else { return }
            self.commitText()
            self.copyAndClose()
        }
        toolbar.onClose = { [weak self] in
            guard let self else { return }
            self.coordinator?.overlayDidRequestFinish(self)
        }
    }

    private func setupTextEditor() {
        textEditor.onCommit = { [weak self] text, origin in
            guard let self else { return }
            self.annotations.append(.text(text, origin))
            self.toolbar.setUndoEnabled(true)
            self.needsDisplay = true
        }
        textEditor.onFinish = { [weak self] in
            guard let self else { return }
            if self.window?.firstResponder is NSText {
                self.window?.makeFirstResponder(self)
            }
            self.needsDisplay = true
        }
    }

    func prepareSelectingForTest(selection: CGRect) {
        self.selection = selection
        self.phase = .selecting
        toolbar.isHidden = true
        needsDisplay = true
    }

    func prepareForTest(selection: CGRect, annotations: [Annotation], tool: Tool?) {
        self.selection = selection
        self.annotations = annotations
        self.tool = tool
        self.phase = .editing
        toolbar.setSelectedTool(tool)
        toolbar.setUndoEnabled(!annotations.isEmpty)
        positionToolbar()
        needsDisplay = true
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let needsBaseCrop = !annotations.isEmpty || currentAnnotation != nil
        let baseCrop = needsBaseCrop ? selection.flatMap {
            CaptureImageCropper.crop(image: baseImage, bounds: bounds.size, rect: $0)
        } : nil
        let state = CaptureOverlayRenderState(
            bounds: bounds,
            selection: selection,
            annotations: annotations,
            currentAnnotation: currentAnnotation,
            phase: phase,
            isInactive: isInactive,
            toast: toast,
            baseCrop: baseCrop
        )
        renderer.draw(state, in: ctx)
    }

    private func showToast(_ message: String) {
        toast = message
        needsDisplay = true
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(
            timeInterval: 1.6,
            target: self,
            selector: #selector(clearToast),
            userInfo: nil,
            repeats: false
        )
    }

    @objc private func clearToast() {
        toast = nil
        needsDisplay = true
    }

    // MARK: - Coordinates

    override func layout() {
        super.layout()
        positionToolbar()
    }

    private func positionToolbar() {
        guard let selection, phase != .idle, phase != .selecting, !isInactive else {
            toolbar.isHidden = true
            return
        }
        toolbar.isHidden = false
        let width = toolbar.preferredWidth
        let height = AnnotationToolbarView.height
        var x = selection.midX - width / 2
        x = max(8, min(x, bounds.width - width - 8))
        var y = selection.maxY + 8
        if y + height > bounds.height - 8 {
            y = selection.minY - height - 8
        }
        if y < 8 {
            y = max(8, min(bounds.height - height - 8, selection.maxY + 8))
        }
        toolbar.frame = CGRect(x: x, y: y, width: width, height: height)
        toolbar.needsLayout = true
    }

    private func makeShot() -> Shot? {
        commitText()
        guard let selection else { return nil }
        return CaptureImageCropper.renderShot(
            image: baseImage,
            bounds: bounds,
            selection: selection,
            annotations: annotations
        )
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        guard !isInactive else { return }
        commitText()
        window?.makeFirstResponder(self)

        let point = clampToBounds(convert(event.locationInWindow, from: nil))

        if event.clickCount == 2, let selection, selection.contains(point), tool == nil {
            copyAndClose()
            return
        }

        if let selection {
            if tool == nil, let edges = SelectionGeometry.edges(at: point, in: selection) {
                resizeEdges = edges
                dragStart = point
                dragOriginalSelection = selection
                phase = .resizing
                return
            }
            if selection.contains(point) {
                if let tool {
                    if tool == .text {
                        beginText(at: point)
                        return
                    }
                    // Annotations are stored in selection-local points: the
                    // preview translates by the selection origin and export
                    // renders straight into the crop.
                    let local = selectionLocal(point)
                    dragStart = local
                    currentAnnotation = tool == .pen ? .pen(points: [local]) : draftAnnotation(tool: tool, end: local)
                    phase = .drawing
                    needsDisplay = true
                    return
                }
                dragStart = point
                dragOriginalSelection = selection
                phase = .moving
                return
            }
        }

        clearSelectionState()
        dragStart = point
        selection = CGRect(origin: point, size: .zero)
        phase = .selecting
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isInactive else { return }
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
            updateResize(to: point)
        case .drawing:
            let local = selectionLocal(point)
            if let current = currentAnnotation, case .pen(var points) = current {
                points.append(local)
                currentAnnotation = .pen(points: points)
            } else if let tool {
                currentAnnotation = draftAnnotation(tool: tool, end: local)
            }
        default:
            break
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard !isInactive else { return }
        switch phase {
        case .selecting:
            guard var rect = selection?.integral else {
                phase = .idle
                break
            }
            rect = rect.intersection(bounds)
            if rect.width < 8 || rect.height < 8 {
                selection = nil
                phase = .idle
                toolbar.isHidden = true
            } else {
                selection = rect
                phase = .editing
                coordinator?.overlayDidBeginSelection(self)
                positionToolbar()
            }
        case .moving, .resizing:
            phase = .editing
            positionToolbar()
        case .drawing:
            finishAnnotation()
            phase = .editing
        default:
            break
        }
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    private func draftAnnotation(tool: Tool, end: CGPoint) -> Annotation? {
        switch tool {
        case .rect:
            return .rect(CGRect(from: dragStart, to: end))
        case .ellipse:
            return .ellipse(CGRect(from: dragStart, to: end))
        case .arrow:
            return .arrow(from: dragStart, to: end)
        case .mosaic:
            return .mosaic(CGRect(from: dragStart, to: end))
        case .pen, .text:
            return nil
        }
    }

    private func finishAnnotation() {
        guard let annotation = currentAnnotation else { return }
        currentAnnotation = nil
        let keep: Bool
        switch annotation {
        case .rect(let rect), .ellipse(let rect), .mosaic(let rect):
            keep = rect.width >= 4 && rect.height >= 4
        case .arrow(let from, let to):
            keep = hypot(to.x - from.x, to.y - from.y) >= 6
        case .pen(let points):
            keep = points.count >= 2
        case .text:
            keep = true
        }
        if keep {
            annotations.append(annotation)
            toolbar.setUndoEnabled(true)
        }
    }

    private func undoLastAnnotation() {
        guard !annotations.isEmpty else { return }
        annotations.removeLast()
        toolbar.setUndoEnabled(!annotations.isEmpty)
        needsDisplay = true
    }

    private func updateResize(to point: CGPoint) {
        guard let original = dragOriginalSelection, !resizeEdges.isEmpty else { return }
        let delta = CGVector(dx: point.x - dragStart.x, dy: point.y - dragStart.y)
        let newRect = SelectionGeometry.resized(
            original,
            by: delta,
            edges: resizeEdges,
            within: bounds
        )
        guard let oldSelection = selection else {
            selection = newRect
            return
        }
        let shift = CGPoint(
            x: oldSelection.minX - newRect.minX,
            y: oldSelection.minY - newRect.minY
        )
        if shift != .zero {
            annotations = annotations.map { $0.translated(by: shift) }
        }
        selection = newRect
        positionToolbar()
    }

    private func clearSelectionState() {
        annotations.removeAll()
        currentAnnotation = nil
        tool = nil
        toolbar.setSelectedTool(nil)
        toolbar.setUndoEnabled(false)
        toolbar.isHidden = true
        selection = nil
    }

    private func clampToBounds(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(0, point.x), bounds.width),
            y: min(max(0, point.y), bounds.height)
        )
    }

    private func selectionLocal(_ point: CGPoint) -> CGPoint {
        guard let selection else { return point }
        return CGPoint(x: point.x - selection.minX, y: point.y - selection.minY)
    }

    // MARK: - Actions

    private func copyAndClose() {
        guard let shot = makeShot() else { return }
        exporter.copyToPasteboard(shot)
        coordinator?.overlayDidRequestFinish(self)
    }

    private func saveAndClose() {
        guard let shot = makeShot() else { return }
        if exporter.save(shot) != nil {
            coordinator?.overlayDidRequestFinish(self)
        } else {
            showToast("保存失败")
        }
    }

    private func pinShot() {
        guard let shot = makeShot(), let selection, let window else { return }
        let globalRect = CGRect(
            x: window.frame.minX + selection.minX,
            y: window.frame.maxY - selection.maxY,
            width: selection.width,
            height: selection.height
        )
        coordinator?.overlay(self, pin: shot, at: globalRect)
        coordinator?.overlayDidRequestFinish(self)
    }

    private func recognizeText() {
        guard let selection,
              let crop = CaptureImageCropper.crop(image: baseImage, bounds: bounds.size, rect: selection) else {
            return
        }
        showToast("正在识别文字…")
        textRecognizer.recognize(in: crop) { [weak self] text in
            guard let self else { return }
            guard let text else {
                self.showToast("未识别到文字")
                return
            }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            self.showToast("已复制识别文字")
        }
    }

    func setInactive() {
        isInactive = true
        toolbar.isHidden = true
        needsDisplay = true
    }

    // MARK: - Text tool

    private func beginText(at point: CGPoint) {
        textEditor.begin(
            at: point,
            localOrigin: selectionLocal(point),
            maxWidth: max(60, bounds.width - point.x - 10),
            in: self
        )
    }

    private func commitText() {
        textEditor.commit()
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        guard !textEditor.isEditing else {
            super.keyDown(with: event)
            return
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let characters = event.charactersIgnoringModifiers?.lowercased() ?? ""

        if flags.contains(.command) {
            switch characters {
            case "z":
                undoLastAnnotation()
                return
            case "c":
                copyAndClose()
                return
            case "s":
                saveAndClose()
                return
            default:
                break
            }
            super.keyDown(with: event)
            return
        }

        switch event.keyCode {
        case 53:
            coordinator?.overlayDidRequestFinish(self)
        case 36, 76:
            copyAndClose()
        default:
            switch characters {
            case "r": selectToolFromKeyboard(.rect)
            case "o": selectToolFromKeyboard(.ellipse)
            case "a": selectToolFromKeyboard(.arrow)
            case "p": selectToolFromKeyboard(.pen)
            case "m": selectToolFromKeyboard(.mosaic)
            case "t": selectToolFromKeyboard(.text)
            default: super.keyDown(with: event)
            }
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !textEditor.isEditing, event.modifierFlags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "z":
            undoLastAnnotation()
            return true
        case "c":
            copyAndClose()
            return true
        case "s":
            saveAndClose()
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        coordinator?.overlayDidRequestFinish(self)
    }

    private func selectToolFromKeyboard(_ newTool: Tool) {
        applyTool(tool == newTool ? nil : newTool)
    }

    private func applyTool(_ next: Tool?) {
        tool = next
        toolbar.setSelectedTool(next)
        window?.makeFirstResponder(self)
        window?.invalidateCursorRects(for: self)
        if let next {
            if next == .text {
                showToast("文字：点击选区内位置后输入")
            } else {
                showToast("\(next.title)：在选区内按住拖动绘制")
            }
        } else {
            showToast("工具已关闭，可拖动或缩放选区")
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    // MARK: - Cursors

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
        guard !isInactive, let selection, phase == .editing || phase == .drawing else { return }

        if tool == nil {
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
}
