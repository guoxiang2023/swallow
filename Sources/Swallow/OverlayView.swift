import AppKit

@MainActor
protocol OverlayCoordinating: AnyObject {
    func overlayDidBeginSelection(_ view: OverlayView)
    func overlayDidRequestFinish(_ view: OverlayView)
    func overlay(_ view: OverlayView, pin shot: Shot, at globalRect: CGRect)
    func overlayDidRequestScrollCapture(_ view: OverlayView)
}

final class OverlayView: NSView, NSTextFieldDelegate {

    weak var coordinator: OverlayCoordinating?
    let screen: NSScreen
    let baseImage: CGImage

    private enum Phase: Equatable {
        case idle
        case selecting
        case moving
        case resizing
        case drawing
        case editing
    }

    private struct EdgeFlags: OptionSet {
        let rawValue: Int
        static let left = EdgeFlags(rawValue: 1 << 0)
        static let right = EdgeFlags(rawValue: 1 << 1)
        static let top = EdgeFlags(rawValue: 1 << 2)
        static let bottom = EdgeFlags(rawValue: 1 << 3)
    }

    private let toolbar = ToolbarView(frame: .zero)
    private var selection: CGRect?
    private var annotations: [Annotation] = []
    private var tool: Tool?
    private var phase: Phase = .idle
    private var dragStart: CGPoint = .zero
    private var dragOriginalSelection: CGRect?
    private var resizeEdges: EdgeFlags = []
    private var currentAnnotation: Annotation?
    private var textField: NSTextField?
    private var textFieldOrigin: CGPoint?
    private var toast: String?
    private var toastTimer: Timer?
    private var isInactive = false

    var selectionRect: CGRect? { selection }

    /// The selected pixels from the frozen full-screen capture. This becomes
    /// the first frame of a scrolling capture, so the page top is never lost.
    var initialCrop: CGImage? {
        guard let selection, bounds.width > 0, bounds.height > 0 else { return nil }
        let sx = CGFloat(baseImage.width) / bounds.width
        let sy = CGFloat(baseImage.height) / bounds.height
        var rect = CGRect(
            x: selection.minX * sx,
            y: selection.minY * sy,
            width: selection.width * sx,
            height: selection.height * sy
        ).integral
        rect = rect.intersection(CGRect(x: 0, y: 0, width: baseImage.width, height: baseImage.height))
        guard rect.width > 1, rect.height > 1 else { return nil }
        return baseImage.cropping(to: rect)
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(frame frameRect: NSRect, baseImage: CGImage, screen: NSScreen) {
        self.baseImage = baseImage
        self.screen = screen
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupToolbar()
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
            if self.textField != nil {
                self.cancelTextEditing()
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

        if isInactive {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.62).cgColor)
            ctx.fill(bounds)
            drawPill("截图进行中 · 按 Esc 取消", font: .systemFont(ofSize: 13), centerX: bounds.midX, top: 44)
            return
        }

        if let selection {
            ctx.saveGState()
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.42).cgColor)
            ctx.addRect(bounds)
            ctx.addRect(selection)
            ctx.fillPath(using: .evenOdd)
            ctx.restoreGState()

            if !annotations.isEmpty || currentAnnotation != nil, let crop = baseCrop(for: selection) {
                ctx.saveGState()
                ctx.clip(to: selection)
                ctx.translateBy(x: selection.minX, y: selection.minY)
                for annotation in annotations {
                    AnnotationRenderer.draw(annotation, in: ctx, baseCrop: crop, selectionSize: selection.size)
                }
                if let currentAnnotation {
                    AnnotationRenderer.draw(currentAnnotation, in: ctx, baseCrop: crop, selectionSize: selection.size)
                }
                ctx.restoreGState()
            }

            drawSelectionBorder(selection, ctx: ctx)

            if phase == .selecting || phase == .resizing || phase == .moving {
                drawSizeBadge(for: selection)
            }
        } else {
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.fill(bounds)
        }

        if phase == .idle {
            drawPill("拖动选择截图区域 · Esc 取消", font: .systemFont(ofSize: 13), centerX: bounds.midX, top: 44)
        }
        if let toast {
            drawPill(toast, font: .systemFont(ofSize: 13), centerX: bounds.midX, top: 96)
        }
    }

    private func drawSelectionBorder(_ rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(3)
        ctx.stroke(rect)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.95).cgColor)
        ctx.setLineWidth(1)
        ctx.stroke(rect)

        let handle: CGFloat = 6
        let corners = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.maxX, y: rect.maxY)
        ]
        for corner in corners {
            let square = CGRect(
                x: corner.x - handle / 2,
                y: corner.y - handle / 2,
                width: handle,
                height: handle
            )
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(square)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.5).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(square)
        }
        ctx.restoreGState()
    }

    private func drawSizeBadge(for rect: CGRect) {
        let text = "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded()))"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        var top = rect.minY - textSize.height - 6
        if top < 6 { top = rect.minY + 8 }
        let background = CGRect(
            x: rect.minX,
            y: top,
            width: textSize.width + 12,
            height: textSize.height + 5
        )
        NSColor(calibratedWhite: 0.08, alpha: 0.82).setFill()
        NSBezierPath(roundedRect: background, xRadius: 4, yRadius: 4).fill()
        (text as NSString).draw(
            at: CGPoint(x: background.minX + 6, y: background.minY + 2),
            withAttributes: attributes
        )
    }

    private func drawPill(
        _ text: String,
        font: NSFont,
        centerX: CGFloat,
        top: CGFloat
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white.withAlphaComponent(0.95)
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let horizontal: CGFloat = 10
        let vertical: CGFloat = 6
        let rect = CGRect(
            x: centerX - textSize.width / 2 - horizontal,
            y: top,
            width: textSize.width + horizontal * 2,
            height: textSize.height + vertical * 2
        )
        NSColor(calibratedWhite: 0.08, alpha: 0.82).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()
        (text as NSString).draw(
            at: CGPoint(x: rect.minX + horizontal, y: rect.minY + vertical - 1),
            withAttributes: attributes
        )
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
        let height = ToolbarView.height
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

    private func baseCrop(for rect: CGRect) -> CGImage? {
        let clipped = rect.intersection(bounds)
        guard clipped.width > 0, clipped.height > 0, bounds.width > 0, bounds.height > 0 else { return nil }
        let scaleX = CGFloat(baseImage.width) / bounds.width
        let scaleY = CGFloat(baseImage.height) / bounds.height
        var pixelRect = CGRect(
            x: clipped.minX * scaleX,
            y: clipped.minY * scaleY,
            width: clipped.width * scaleX,
            height: clipped.height * scaleY
        ).integral
        let imageBounds = CGRect(x: 0, y: 0, width: baseImage.width, height: baseImage.height)
        pixelRect = pixelRect.intersection(imageBounds)
        guard pixelRect.width >= 1, pixelRect.height >= 1 else { return nil }
        return baseImage.cropping(to: pixelRect)
    }

    private func makeShot() -> Shot? {
        commitText()
        guard let selection else { return nil }
        let outputRect = selection.integral.intersection(bounds)
        guard outputRect.width >= 2, outputRect.height >= 2 else { return nil }
        guard let crop = baseCrop(for: outputRect) else { return nil }
        let pointSize = CGSize(width: outputRect.width, height: outputRect.height)
        guard let rendered = AnnotationRenderer.render(
            baseCrop: crop,
            annotations: annotations,
            pointSize: pointSize
        ) else { return nil }
        return Shot(image: rendered, pointSize: pointSize)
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
            if tool == nil, let edges = edges(at: point, in: selection) {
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
            let dx = point.x - dragStart.x
            let dy = point.y - dragStart.y
            var origin = CGPoint(x: original.minX + dx, y: original.minY + dy)
            origin.x = min(max(0, origin.x), max(0, bounds.width - original.width))
            origin.y = min(max(0, origin.y), max(0, bounds.height - original.height))
            selection = CGRect(origin: origin, size: original.size)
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
        let dx = point.x - dragStart.x
        let dy = point.y - dragStart.y
        let minimum: CGFloat = 20

        var minX = original.minX
        var maxX = original.maxX
        var minY = original.minY
        var maxY = original.maxY

        if resizeEdges.contains(.left) {
            minX = max(0, min(original.minX + dx, maxX - minimum))
        }
        if resizeEdges.contains(.right) {
            maxX = min(bounds.width, max(original.maxX + dx, minX + minimum))
        }
        if resizeEdges.contains(.top) {
            minY = max(0, min(original.minY + dy, maxY - minimum))
        }
        if resizeEdges.contains(.bottom) {
            maxY = min(bounds.height, max(original.maxY + dy, minY + minimum))
        }

        let newRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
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

    private func edges(at point: CGPoint, in rect: CGRect) -> EdgeFlags? {
        let tolerance: CGFloat = 6
        guard point.x >= rect.minX - tolerance,
              point.x <= rect.maxX + tolerance,
              point.y >= rect.minY - tolerance,
              point.y <= rect.maxY + tolerance else { return nil }
        var edges: EdgeFlags = []
        if abs(point.x - rect.minX) <= tolerance { edges.insert(.left) }
        if abs(point.x - rect.maxX) <= tolerance { edges.insert(.right) }
        if abs(point.y - rect.minY) <= tolerance { edges.insert(.top) }
        if abs(point.y - rect.maxY) <= tolerance { edges.insert(.bottom) }
        return edges.isEmpty ? nil : edges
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
        ImageOutput.copyToPasteboard(shot)
        coordinator?.overlayDidRequestFinish(self)
    }

    private func saveAndClose() {
        guard let shot = makeShot() else { return }
        if ImageOutput.save(shot) != nil {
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
        guard let selection = selection?.integral.intersection(bounds), let crop = baseCrop(for: selection) else {
            return
        }
        showToast("正在识别文字…")
        OCRService.recognize(in: crop) { [weak self] text in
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
        commitText()
        textFieldOrigin = selectionLocal(point)
        let font = NSFont.systemFont(ofSize: AnnotationRenderer.textFontSize)
        let height = ceil(font.ascender - font.descender) + 6
        let maxWidth = max(60, bounds.width - point.x - 10)
        let width = min(240, maxWidth)
        let field = NSTextField(frame: CGRect(x: point.x, y: point.y, width: width, height: height))
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = font
        field.textColor = NSColor(srgbRed: 1.0, green: 0.23, blue: 0.18, alpha: 1.0)
        field.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.delegate = self
        field.target = self
        field.action = #selector(textFieldAction)
        addSubview(field)
        textField = field
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
    }

    @objc private func textFieldAction() {
        commitText()
    }

    private func commitText() {
        guard let field = textField else { return }
        let string = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let origin = textFieldOrigin ?? selectionLocal(field.frame.origin)
        textFieldOrigin = nil
        textField = nil
        field.delegate = nil
        field.removeFromSuperview()
        if window?.firstResponder is NSText {
            window?.makeFirstResponder(self)
        }
        if !string.isEmpty {
            annotations.append(.text(string, origin))
            toolbar.setUndoEnabled(true)
        }
        needsDisplay = true
    }

    private func cancelTextEditing() {
        guard let field = textField else { return }
        textFieldOrigin = nil
        textField = nil
        field.delegate = nil
        field.removeFromSuperview()
        if window?.firstResponder is NSText {
            window?.makeFirstResponder(self)
        }
        needsDisplay = true
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        if textField != nil {
            commitText()
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancelTextEditing()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitText()
            return true
        }
        return false
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        guard textField == nil else {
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
        guard textField == nil, event.modifierFlags.contains(.command) else {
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

private extension CGRect {
    init(from: CGPoint, to: CGPoint) {
        self.init(
            x: min(from.x, to.x),
            y: min(from.y, to.y),
            width: abs(to.x - from.x),
            height: abs(to.y - from.y)
        )
    }
}
