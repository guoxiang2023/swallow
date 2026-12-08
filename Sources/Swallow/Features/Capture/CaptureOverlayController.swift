import AppKit

@MainActor
final class CaptureOverlayController: CaptureOverlayCoordinating {

    private let screenCapture: ScreenCapturing
    private let permission: ScreenPermissionProviding
    private let exporter: ShotExporting
    private let textRecognizer: TextRecognizing

    private var windows: [CaptureOverlayWindow] = []
    private var activeWindow: CaptureOverlayWindow?
    private var isCapturing = false
    private var previousApp: NSRunningApplication?
    private var scrollSession: ScrollCaptureSession?

    var onPermissionRequired: (() -> Void)?

    init(
        screenCapture: ScreenCapturing = ScreenCaptureService(),
        permission: ScreenPermissionProviding = ScreenPermissionService(),
        exporter: ShotExporting = ShotExporter(),
        textRecognizer: TextRecognizing = OCRService()
    ) {
        self.screenCapture = screenCapture
        self.permission = permission
        self.exporter = exporter
        self.textRecognizer = textRecognizer
    }

    var isActive: Bool {
        !windows.isEmpty
    }

    func beginCapture() {
        guard !isActive, !isCapturing else { return }
        guard permission.isGranted else {
            permission.request()
            onPermissionRequired?()
            return
        }

        let screens = NSScreen.screens
        let displayIDs = screens.compactMap { Self.displayID(of: $0) }
        isCapturing = true

        Task { @MainActor in
            defer { self.isCapturing = false }
            do {
                let images = try await screenCapture.capture(displayIDs: displayIDs)
                self.present(images: images, screens: screens)
            } catch {
                self.showCaptureError(error)
            }
        }
    }

    func overlayDidBeginSelection(_ view: CaptureOverlayView) {
        guard let window = window(for: view) else { return }
        guard activeWindow == nil else { return }
        activeWindow = window
        for other in windows where other !== window {
            other.overlayView?.setInactive()
            other.ignoresMouseEvents = true
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
    }

    func overlayDidRequestFinish(_ view: CaptureOverlayView) {
        finish()
    }

    func overlay(_ view: CaptureOverlayView, pin shot: Shot, at globalRect: CGRect) {
        PinnedScreenshotPanels.show(shot: shot, near: globalRect, screen: view.screen, exporter: exporter)
    }

    func overlayDidRequestScrollCapture(_ view: CaptureOverlayView) {
        guard let selection = view.selectionRect,
              let initialFrame = view.initialCrop,
              let displayID = Self.displayID(of: view.screen),
              window(for: view) != nil else {
            showMessage("无法开始长截图", detail: "请重新选择截图区域后再试。")
            return
        }

        // Keep the windows alive but off screen: ScreenCaptureKit must see the
        // live page, while the session owns the HUD and completion.
        for window in windows {
            window.orderOut(nil)
        }

        let session = ScrollCaptureSession(
            selection: selection,
            screen: view.screen,
            displayID: displayID,
            initialFrame: initialFrame,
            previousApp: previousApp,
            permission: permission
        ) { [weak self] outcome in
            self?.finishScrollCapture(outcome)
        }
        scrollSession = session
        session.start()
    }

    private func finishScrollCapture(_ outcome: ScrollCaptureSession.Outcome) {
        scrollSession = nil
        let closing = windows
        windows.removeAll()
        activeWindow = nil
        for window in closing {
            window.orderOut(nil)
            window.close()
        }

        switch outcome {
        case .finished(let shot):
            previousApp = nil
            ScrollCapturePreviewWindow.show(shot: shot, exporter: exporter)
        case .cancelled:
            previousApp?.activate()
            previousApp = nil
        case .failed(let error):
            NSApp.activate()
            showMessage("长截图未完成", detail: error.localizedDescription)
            previousApp?.activate()
            previousApp = nil
        }
    }

    private func showMessage(_ message: String, detail: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    private func window(for view: CaptureOverlayView) -> CaptureOverlayWindow? {
        windows.first { $0.overlayView === view }
    }

    private func present(images: [CGDirectDisplayID: CGImage], screens: [NSScreen]) {
        guard !screens.isEmpty else { return }
        previousApp = NSWorkspace.shared.frontmostApplication

        for screen in screens {
            guard let id = Self.displayID(of: screen), let image = images[id] else { continue }
            let window = CaptureOverlayWindow(screen: screen)
            let container = CaptureOverlayContentView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                baseImage: image,
                screen: screen,
                exporter: exporter,
                textRecognizer: textRecognizer
            )
            container.canvas.coordinator = self
            window.contentView = container
            window.canvasView = container.canvas
            windows.append(window)
        }

        guard let first = windows.first else {
            showCaptureError(ScreenCaptureError.noDisplays)
            return
        }

        // Show the already-rendered screenshot first; activation and key-window
        // changes then happen behind the opaque overlay instead of on screen.
        for window in windows {
            window.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)

        let mouse = NSEvent.mouseLocation
        let target = windows.first { $0.frame.contains(mouse) } ?? first
        target.makeKeyAndOrderFront(nil)
        if let canvas = target.canvasView {
            target.makeFirstResponder(canvas)
        }
    }

    private func finish() {
        activeWindow = nil
        let closing = windows
        windows.removeAll()
        for window in closing {
            window.orderOut(nil)
            window.close()
        }
        previousApp?.activate()
        previousApp = nil
    }

    private func showCaptureError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "截图失败"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "好")
        NSApp.activate()
        alert.runModal()
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
