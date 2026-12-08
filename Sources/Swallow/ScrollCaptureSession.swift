import AppKit
import ScreenCaptureKit

struct LongShot {
    let image: CGImage
    let pointSize: CGSize
    let warning: String?
}

enum ScrollCaptureError: LocalizedError {
    case noDisplay
    case noPermission
    case noScroll
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .noDisplay:
            return "没有找到要截取的屏幕。"
        case .noPermission:
            return "缺少屏幕录制权限。请在系统设置中允许 Swallow 录制屏幕，然后重新启动应用。"
        case .noScroll:
            return "没有检测到滚动内容。请先向下滚动页面，等内容变化后再点完成。"
        case .captureFailed(let message):
            return "滚动截图失败：\(message)"
        }
    }
}

@MainActor
final class ScrollCaptureSession {
    enum Outcome {
        case finished(LongShot)
        case cancelled
        case failed(Error)
    }

    private let selection: CGRect
    private let screen: NSScreen
    private let displayID: CGDirectDisplayID
    private let previousApp: NSRunningApplication?
    private let pointPixelScale: CGFloat
    private let completion: (Outcome) -> Void

    private var hud: ScrollCaptureHUD?
    private var stitcher: ScrollStitcher?
    private var filter: SCContentFilter?
    private var configuration: SCStreamConfiguration?
    private var loopTask: Task<Void, Never>?
    private var finishing = false
    private var didComplete = false
    private var consecutiveFailures = 0
    private var limitReached = false
    private var lastStatus = ""

    init(
        selection: CGRect,
        screen: NSScreen,
        displayID: CGDirectDisplayID,
        initialFrame: CGImage,
        previousApp: NSRunningApplication?,
        completion: @escaping (Outcome) -> Void
    ) {
        self.selection = selection
        self.screen = screen
        self.displayID = displayID
        self.previousApp = previousApp
        self.completion = completion
        self.pointPixelScale = max(1, CGFloat(initialFrame.width) / max(1, selection.width))
        self.stitcher = ScrollStitcher(frame: initialFrame)
    }

    func start() {
        guard stitcher != nil else {
            complete(.failed(ScrollCaptureError.captureFailed("无法读取初始画面")))
            return
        }

        let hud = ScrollCaptureHUD(frame: hudFrame())
        hud.onFinish = { [weak self] in self?.requestFinish() }
        hud.onCancel = { [weak self] in self?.cancel() }
        self.hud = hud
        setStatus("向下滚动页面，完成后点勾", warning: false)
        hud.orderFrontRegardless()
        previousApp?.activate()
        loopTask = Task { [weak self] in
            await self?.run()
        }
    }

    func requestFinish() {
        guard !finishing, !didComplete else { return }
        finishing = true
        hud?.setFinishEnabled(false)
        setStatus("正在生成长图…", warning: false)
    }

    func cancel() {
        complete(.cancelled)
    }

    private func run() async {
        do {
            guard ScreenPermission.isGranted else { throw ScrollCaptureError.noPermission }
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                throw ScrollCaptureError.noDisplay
            }

            let ownApps = content.applications.filter {
                $0.bundleIdentifier == Bundle.main.bundleIdentifier
            }
            let filter = SCContentFilter(
                display: display,
                excludingApplications: ownApps,
                exceptingWindows: []
            )
            let scale = max(1, CGFloat(filter.pointPixelScale))
            let configuration = SCStreamConfiguration()
            configuration.width = max(1, Int((CGFloat(display.width) * scale).rounded()))
            configuration.height = max(1, Int((CGFloat(display.height) * scale).rounded()))
            configuration.captureResolution = .best
            configuration.scalesToFit = false
            configuration.preservesAspectRatio = true
            configuration.showsCursor = false
            configuration.capturesAudio = false
            self.filter = filter
            self.configuration = configuration

            // Give the overlay time to disappear and the user time to focus the page.
            try? await Task.sleep(nanoseconds: 350_000_000)

            while !Task.isCancelled && !finishing {
                do {
                    if let full = try await captureOne() {
                        process(full)
                    }
                    consecutiveFailures = 0
                } catch {
                    consecutiveFailures += 1
                    if consecutiveFailures >= 4 {
                        throw ScrollCaptureError.captureFailed(error.localizedDescription)
                    }
                    setStatus("截取中断，正在重试…", warning: true)
                }
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 180_000_000)
            }

            if Task.isCancelled { return }
            await finalize()
        } catch is CancellationError {
            return
        } catch {
            complete(.failed(error))
        }
    }

    private func captureOne() async throws -> CGImage? {
        guard let filter, let configuration else { return nil }
        return try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: configuration
        )
    }

    private func process(_ full: CGImage) {
        guard let stitcher, let frame = crop(full) else { return }
        let result = stitcher.addFrame(frame)
        switch result {
        case .appended:
            setStatus("已拼合 \(stitcher.totalPixelHeight) px · 继续向下滚动", warning: false)
        case .duplicate:
            break
        case .noOverlap:
            setStatus("滚动过快，请慢一点或往回滚一些", warning: true)
        case .limitReached:
            if !limitReached {
                limitReached = true
                setStatus("已达到长度上限，可以点勾完成", warning: true)
            }
        }
    }

    private func finalize() async {
        setStatus("正在生成长图…", warning: false)
        // One last frame catches the content after the final scroll.
        if let full = try? await captureOne() {
            process(full)
        }
        guard let stitcher else {
            complete(.failed(ScrollCaptureError.captureFailed("没有可用的截图")))
            return
        }
        guard stitcher.appendedFrames > 1 else {
            complete(.failed(ScrollCaptureError.noScroll))
            return
        }
        let hadGap = stitcher.hadGap
        guard let image = stitcher.makeImage() else {
            complete(.failed(ScrollCaptureError.captureFailed("无法生成长图")))
            return
        }
        // Free the accumulated strips before the preview creates its image rep.
        self.stitcher = nil

        let pointSize = CGSize(
            width: CGFloat(image.width) / pointPixelScale,
            height: CGFloat(image.height) / pointPixelScale
        )
        var warnings: [String] = []
        if hadGap {
            warnings.append("部分内容因滚动过快未拼接")
        }
        if limitReached {
            warnings.append("已达到长度上限")
        }
        let warning = warnings.isEmpty ? nil : warnings.joined(separator: "；")
        complete(.finished(LongShot(image: image, pointSize: pointSize, warning: warning)))
    }

    private func crop(_ full: CGImage) -> CGImage? {
        guard screen.frame.width > 0, screen.frame.height > 0 else { return nil }
        let sx = CGFloat(full.width) / screen.frame.width
        let sy = CGFloat(full.height) / screen.frame.height
        var rect = CGRect(
            x: selection.minX * sx,
            y: selection.minY * sy,
            width: selection.width * sx,
            height: selection.height * sy
        ).integral
        rect = rect.intersection(CGRect(x: 0, y: 0, width: full.width, height: full.height))
        guard rect.width > 1, rect.height > 1 else { return nil }
        return full.cropping(to: rect)
    }

    private func setStatus(_ text: String, warning: Bool) {
        guard text != lastStatus else { return }
        lastStatus = text
        hud?.setStatus(text, warning: warning)
    }

    private func complete(_ outcome: Outcome) {
        guard !didComplete else { return }
        didComplete = true
        finishing = true
        loopTask?.cancel()
        loopTask = nil
        let closingHUD = hud
        hud = nil
        closingHUD?.orderOut(nil)
        closingHUD?.close()
        completion(outcome)
    }

    private func hudFrame() -> CGRect {
        let globalSelection = CGRect(
            x: screen.frame.minX + selection.minX,
            y: screen.frame.maxY - selection.maxY,
            width: selection.width,
            height: selection.height
        )
        let size = CGSize(width: 340, height: 56)
        var x = globalSelection.midX - size.width / 2
        var y = globalSelection.minY - size.height - 10
        if y < screen.frame.minY + 8 {
            y = globalSelection.maxY + 10
        }
        if y + size.height > screen.frame.maxY - 8 {
            y = screen.frame.maxY - size.height - 8
        }
        x = min(max(x, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        y = min(max(y, screen.frame.minY + 8), screen.frame.maxY - size.height - 8)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

@MainActor
final class ScrollCaptureHUD: NSPanel {
    var onFinish: (() -> Void)?
    var onCancel: (() -> Void)?
    private let hudView: ScrollCaptureHUDView

    init(frame: CGRect) {
        hudView = ScrollCaptureHUDView(frame: CGRect(origin: .zero, size: frame.size))
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .none
        contentView = hudView
        hudView.onFinish = { [weak self] in self?.onFinish?() }
        hudView.onCancel = { [weak self] in self?.onCancel?() }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setStatus(_ text: String, warning: Bool) {
        hudView.setStatus(text, warning: warning)
    }

    func setFinishEnabled(_ enabled: Bool) {
        hudView.setFinishEnabled(enabled)
    }
}

@MainActor
private final class ScrollCaptureHUDView: NSView {
    var onFinish: (() -> Void)?
    var onCancel: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "长截图")
    private let statusLabel = NSTextField(labelWithString: "")
    private let finishButton = ToolButton(symbol: "checkmark", tooltip: "完成长截图", style: .primary)
    private let closeButton = ToolButton(symbol: "xmark", tooltip: "取消长截图")
    private let dot = NSView(frame: .zero)

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.10, alpha: 0.96).cgColor
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        layer?.masksToBounds = true

        dot.wantsLayer = true
        dot.layer?.backgroundColor = NSColor(srgbRed: 1.0, green: 0.27, blue: 0.23, alpha: 1).cgColor
        dot.layer?.cornerRadius = 3
        addSubview(dot)

        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .white
        addSubview(titleLabel)

        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = NSColor.white.withAlphaComponent(0.65)
        statusLabel.lineBreakMode = .byTruncatingTail
        addSubview(statusLabel)

        finishButton.onClick = { [weak self] in self?.onFinish?() }
        closeButton.onClick = { [weak self] in self?.onCancel?() }
        addSubview(finishButton)
        addSubview(closeButton)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let buttonSize: CGFloat = 28
        let right: CGFloat = 12
        let gap: CGFloat = 8
        let closeX = bounds.width - right - buttonSize
        let finishX = closeX - gap - buttonSize
        closeButton.frame = CGRect(x: closeX, y: (bounds.height - buttonSize) / 2, width: buttonSize, height: buttonSize)
        finishButton.frame = CGRect(x: finishX, y: (bounds.height - buttonSize) / 2, width: buttonSize, height: buttonSize)
        dot.frame = CGRect(x: 14, y: (bounds.height - 6) / 2, width: 6, height: 6)
        titleLabel.frame = CGRect(x: 28, y: 9, width: max(0, finishX - 38), height: 17)
        statusLabel.frame = CGRect(x: 28, y: 29, width: max(0, finishX - 38), height: 15)
    }

    func setStatus(_ text: String, warning: Bool) {
        statusLabel.stringValue = text
        statusLabel.textColor = warning
            ? NSColor(srgbRed: 1.0, green: 0.68, blue: 0.20, alpha: 1)
            : NSColor.white.withAlphaComponent(0.65)
    }

    func setFinishEnabled(_ enabled: Bool) {
        finishButton.isEnabled = enabled
        finishButton.alphaValue = enabled ? 1 : 0.4
    }
}
