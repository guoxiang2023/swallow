import AppKit

/// Owns the record-selection overlays, recording lifecycle and completion HUD.
@MainActor
final class ScreenRecordingController: RecordingSelectionCoordinating {

    private let screenCapture: ScreenCapturing
    private let permission: ScreenPermissionProviding
    private let microphone: MicrophonePermissionProviding
    private let exporter: RecordingExporting
    private let hud: RecordingHUDController
    private let recorder: ScreenRecordingProviding?

    private var windows: [RecordingSelectionWindow] = []
    private var activeWindow: RecordingSelectionWindow?
    private var previousApp: NSRunningApplication?
    private var isCapturing = false
    private var isStarting = false
    private var isStopping = false
    private var startGeneration = 0
    private var audioOptions = RecordingAudioOptions.default

    var onPermissionRequired: (() -> Void)?
    var onRecordingStateChanged: ((Bool) -> Void)?
    var onError: ((String, String) -> Void)?

    var isSupported: Bool { recorder != nil }
    var isRecording: Bool { recorder?.isRecording ?? false }
    var isSelecting: Bool { !windows.isEmpty }
    var isActive: Bool { isRecording || isSelecting }

    init(
        screenCapture: ScreenCapturing = ScreenCaptureService(),
        permission: ScreenPermissionProviding = ScreenPermissionService(),
        microphone: MicrophonePermissionProviding = MicrophonePermissionService(),
        exporter: RecordingExporting = RecordingExporter(),
        hud: RecordingHUDController? = nil,
        recorder: ScreenRecordingProviding? = nil
    ) {
        self.screenCapture = screenCapture
        self.permission = permission
        self.microphone = microphone
        self.exporter = exporter
        self.hud = hud ?? RecordingHUDController()
        self.audioOptions = Self.loadAudioOptions()

        if let recorder {
            self.recorder = recorder
        } else if #available(macOS 15.0, *) {
            self.recorder = ScreenRecordingService(permission: permission)
        } else {
            self.recorder = nil
        }

        self.hud.onStop = { [weak self] in
            guard let self else { return }
            Task { @MainActor in await self.stopRecording() }
        }
        self.recorder?.onUnexpectedStop = { [weak self] result, error in
            self?.handleUnexpectedStop(result: result, error: error)
        }
    }

    // MARK: - Entry points

    func toggle() {
        if isRecording || isStopping {
            Task { @MainActor in await stopRecording() }
            return
        }
        if isSelecting {
            cancelSelection()
            return
        }
        guard !isStarting else { return }
        beginSelection()
    }

    func beginSelection() {
        guard recorder != nil else {
            showMessage("无法录制屏幕", RecordingError.unsupportedOS.localizedDescription)
            return
        }
        guard !isCapturing, !isSelecting else { return }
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
                let images = try await self.screenCapture.capture(displayIDs: displayIDs)
                self.present(images: images, screens: screens)
            } catch {
                if !self.permission.isGranted {
                    self.permission.request()
                    self.onPermissionRequired?()
                } else {
                    self.showMessage("无法打开录制区域", error.localizedDescription)
                }
            }
        }
    }

    func openFolder() {
        exporter.openFolder()
    }

    // MARK: - Recording selection delegate

    func recordingSelectionDidBegin(_ view: RecordingSelectionView) {
        guard let window = window(for: view) else { return }
        if let activeWindow, activeWindow !== window { return }
        activeWindow = window
        for other in windows where other !== window {
            other.selectionView?.setInactive()
            other.ignoresMouseEvents = true
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
    }

    func recordingSelection(
        _ view: RecordingSelectionView,
        didRequestStart selection: CGRect,
        audio: RecordingAudioOptions
    ) {
        guard !isStarting, let recorder, window(for: view) != nil else { return }
        guard let displayID = Self.displayID(of: view.screen) else {
            view.showToast("找不到录制屏幕")
            return
        }

        let rect = selection.integral.intersection(view.bounds)
        guard rect.width >= 8, rect.height >= 8 else {
            view.showToast("录制区域太小")
            return
        }

        isStarting = true
        startGeneration += 1
        let generation = startGeneration
        let screen = view.screen
        var effectiveAudio = audio
        view.setBusy(true)

        Task { @MainActor in
            defer { self.isStarting = false }

            if effectiveAudio.microphone {
                let granted = await self.microphone.request()
                if !granted {
                    effectiveAudio.microphone = false
                    self.audioOptions.microphone = false
                    self.saveAudioOptions()
                    view.setMicrophoneEnabled(false)
                    view.showToast(
                        effectiveAudio.systemAudio
                            ? "麦克风未授权，将只录制系统声音"
                            : "麦克风未授权，视频将没有声音"
                    )
                }
            }

            guard generation == self.startGeneration, !self.windows.isEmpty else { return }

            let request = RecordingRequest(
                displayID: displayID,
                sourceRect: rect,
                outputURL: self.exporter.makeOutputURL(),
                audio: effectiveAudio
            )
            view.showToast("正在开始录制…")

            do {
                try await recorder.start(request)

                // The selection can be cancelled while the permission prompt is
                // open. A recording started for a cancelled selection is removed.
                guard generation == self.startGeneration, !self.windows.isEmpty else {
                    if let result = try? await recorder.stop() {
                        try? FileManager.default.removeItem(at: result.url)
                    }
                    self.hud.hide()
                    return
                }

                self.closeSelectionWindows(reactivate: false)
                self.isStopping = false
                self.hud.showRecording(startedAt: Date(), audio: effectiveAudio, on: screen)
                self.onRecordingStateChanged?(true)
                self.previousApp?.activate(options: [])
                self.previousApp = nil
            } catch {
                guard generation == self.startGeneration, !self.windows.isEmpty else {
                    view.setBusy(false)
                    return
                }
                view.setBusy(false)
                self.closeSelectionWindows(reactivate: true)
                if !self.permission.isGranted {
                    self.permission.request()
                    self.onPermissionRequired?()
                } else {
                    self.showMessage("无法开始录制", error.localizedDescription)
                }
            }
        }
    }

    func recordingSelection(_ view: RecordingSelectionView, didChangeAudio audio: RecordingAudioOptions) {
        audioOptions = audio
        saveAudioOptions()
    }

    func recordingSelectionDidRequestCancel(_ view: RecordingSelectionView) {
        cancelSelection()
    }

    // MARK: - Recording lifecycle

    private func stopRecording() async {
        guard let recorder, recorder.isRecording, !isStopping else { return }
        isStopping = true
        hud.showSaving()

        do {
            let result = try await recorder.stop()
            isStopping = false
            onRecordingStateChanged?(false)
            hud.showCompleted(result)
        } catch {
            isStopping = false
            if case RecordingError.notRecording = error {
                return
            }
            onRecordingStateChanged?(false)
            hud.showFailure(error.localizedDescription)
            showMessage("录制已结束，但保存失败", error.localizedDescription)
        }
    }

    private func handleUnexpectedStop(result: RecordingResult?, error: Error) {
        isStopping = false
        onRecordingStateChanged?(false)
        if let result {
            hud.showCompleted(result)
        } else {
            hud.showFailure(error.localizedDescription)
            showMessage("录制意外停止", error.localizedDescription)
        }
    }

    private func cancelSelection() {
        // Invalidate any in-flight start. Its task stops the recorder if it did
        // manage to start after this selection was cancelled.
        startGeneration += 1
        closeSelectionWindows(reactivate: true)
        hud.hide()
    }

    private func closeSelectionWindows(reactivate: Bool) {
        let closing = windows
        windows.removeAll()
        activeWindow = nil
        for window in closing {
            window.orderOut(nil)
            window.close()
        }
        if reactivate {
            previousApp?.activate(options: [])
            previousApp = nil
        }
    }

    // MARK: - Presentation

    private func present(images: [CGDirectDisplayID: CGImage], screens: [NSScreen]) {
        guard !screens.isEmpty else { return }
        if windows.isEmpty {
            previousApp = NSWorkspace.shared.frontmostApplication
        }

        for screen in screens {
            guard let id = Self.displayID(of: screen), let image = images[id] else { continue }
            let window = RecordingSelectionWindow(screen: screen)
            let content = RecordingSelectionContentView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                baseImage: image,
                screen: screen,
                audio: audioOptions,
                coordinator: self
            )
            window.contentView = content
            window.selectionView = content.selectionView
            windows.append(window)
        }

        guard let first = windows.first else {
            if !permission.isGranted {
                permission.request()
                onPermissionRequired?()
            } else {
                showMessage("无法打开录制区域", RecordingError.displayUnavailable.localizedDescription)
            }
            return
        }

        for window in windows {
            window.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)

        let mouse = NSEvent.mouseLocation
        let target = windows.first { $0.frame.contains(mouse) } ?? first
        target.makeKeyAndOrderFront(nil)
        if let view = target.selectionView {
            target.makeFirstResponder(view)
        }
    }

    private func window(for view: RecordingSelectionView) -> RecordingSelectionWindow? {
        windows.first { $0.selectionView === view }
    }

    // MARK: - Preferences and messaging

    private func saveAudioOptions() {
        let defaults = UserDefaults.standard
        defaults.set(audioOptions.systemAudio, forKey: "recordingSystemAudio")
        defaults.set(audioOptions.microphone, forKey: "recordingMicrophone")
    }

    private static func loadAudioOptions() -> RecordingAudioOptions {
        let defaults = UserDefaults.standard
        let system = defaults.object(forKey: "recordingSystemAudio") as? Bool ?? true
        let microphone = defaults.object(forKey: "recordingMicrophone") as? Bool ?? false
        return RecordingAudioOptions(systemAudio: system, microphone: microphone)
    }

    private func showMessage(_ title: String, _ detail: String) {
        onError?(title, detail)
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
