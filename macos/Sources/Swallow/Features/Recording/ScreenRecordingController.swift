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
    private let audioRecorder: AudioRecordingProviding?

    private enum RecordingMode {
        case screen
        case audio
    }

    private var activeMode: RecordingMode?
    private var windows: [RecordingSelectionWindow] = []
    private var activeWindow: RecordingSelectionWindow?
    private var previousApp: NSRunningApplication?
    private var isCapturing = false
    private var isStarting = false
    private var isStopping = false
    private var isPausing = false
    private var startGeneration = 0
    private var audioOptions = RecordingAudioOptions.default

    var onPermissionRequired: (() -> Void)?
    var onRecordingStateChanged: ((Bool) -> Void)?
    var onError: ((String, String) -> Void)?

    var isSupported: Bool { recorder != nil }
    var isAudioSupported: Bool { audioRecorder != nil }
    var isRecording: Bool {
        (activeMode == .screen && recorder?.isRecording == true)
            || (activeMode == .audio && audioRecorder?.isRecording == true)
    }
    var isPaused: Bool {
        (activeMode == .screen && recorder?.isPaused == true)
            || (activeMode == .audio && audioRecorder?.isPaused == true)
    }
    var isAudioRecording: Bool { activeMode == .audio && isRecording }
    var isFinalizing: Bool { activeMode == .screen && recorder?.isFinalizing == true }
    var isSelecting: Bool { !windows.isEmpty }
    var isActive: Bool { isRecording || isSelecting }

    init(
        screenCapture: ScreenCapturing = ScreenCaptureService(),
        permission: ScreenPermissionProviding = ScreenPermissionService(),
        microphone: MicrophonePermissionProviding = MicrophonePermissionService(),
        exporter: RecordingExporting = RecordingExporter(),
        hud: RecordingHUDController? = nil,
        recorder: ScreenRecordingProviding? = nil,
        audioRecorder: AudioRecordingProviding? = nil
    ) {
        self.screenCapture = screenCapture
        self.permission = permission
        self.microphone = microphone
        self.exporter = exporter
        self.hud = hud ?? RecordingHUDController()
        self.audioRecorder = audioRecorder ?? AudioRecordingService()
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
        self.audioRecorder?.onUnexpectedStop = { [weak self] result, error in
            self?.handleUnexpectedStop(result: result, error: error)
        }
        self.hud.onPause = { [weak self] in
            self?.togglePause()
        }
    }

    // MARK: - Entry points

    func toggle() {
        if isFinalizing { return }
        if isRecording || isStopping {
            Task { @MainActor in await stopRecording() }
            return
        }
        if isSelecting {
            cancelSelection()
            return
        }
        guard !isStarting, !isPausing else { return }
        beginSelection()
    }

    /// Starts a microphone-only recording without opening the screen selector.
    func startAudioRecording() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            showMessage("无法开始录音", "找不到可用的屏幕")
            return
        }
        startAudio(on: screen)
    }

    func beginSelection() {
        guard recorder != nil else {
            showMessage("无法录制屏幕", RecordingError.unsupportedOS.localizedDescription)
            return
        }
        guard !isCapturing, !isSelecting, !isRecording, !isFinalizing, !isStarting, !isPausing else {
            return
        }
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

    // MARK: - Audio-only recording

    private func startAudio(on screen: NSScreen) {
        guard let audioRecorder, !isStarting, !isStopping, !isRecording, !isFinalizing, !isPausing else {
            if audioRecorder == nil {
                showMessage("无法录音", "当前环境不支持麦克风录音")
            }
            return
        }
        isStarting = true
        if !isSelecting {
            previousApp = NSWorkspace.shared.frontmostApplication
        }
        closeSelectionWindows(reactivate: false)
        NSApp.activate(ignoringOtherApps: true)

        Task { @MainActor in
            defer { self.isStarting = false }
            let granted = await self.microphone.request()
            guard granted else {
                self.previousApp?.activate(options: [])
                self.previousApp = nil
                self.showMessage(
                    "麦克风未开启",
                    "单独录音需要麦克风权限。请到系统设置 > 隐私与安全性 > 麦克风中允许 Swallow，然后重试。"
                )
                return
            }

            let request = AudioRecordingRequest(
                outputURL: self.exporter.makeOutputURL(fileExtension: "m4a")
            )
            audioRecorder.onLevel = { [weak self] level in
                self?.hud.updateAudioLevel(level)
            }
            do {
                try await audioRecorder.start(request)
                self.activeMode = .audio
                self.hud.showAudioRecording(startedAt: Date(), on: screen)
                self.onRecordingStateChanged?(true)
                self.previousApp?.activate(options: [])
                self.previousApp = nil
            } catch {
                audioRecorder.onLevel = nil
                self.previousApp?.activate(options: [])
                self.previousApp = nil
                self.showMessage("无法开始录音", error.localizedDescription)
            }
        }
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

        // The microphone permission prompt is a system window. The selection
        // overlay sits at screen-saver level and can cover that prompt, making
        // the app look frozen. Close the overlay before asking for access so
        // the prompt is visible and responsive.
        closeSelectionWindows(reactivate: false)
        NSApp.activate(ignoringOtherApps: true)

        Task { @MainActor in
            defer { self.isStarting = false }

            var microphoneDenied = false
            if effectiveAudio.microphone {
                let granted = await self.microphone.request()
                if !granted {
                    effectiveAudio.microphone = false
                    microphoneDenied = true
                    self.audioOptions.microphone = false
                    self.saveAudioOptions()
                }
            }

            guard generation == self.startGeneration else { return }

            let request = RecordingRequest(
                displayID: displayID,
                sourceRect: rect,
                outputURL: self.exporter.makeOutputURL(fileExtension: "mp4"),
                audio: effectiveAudio
            )

            do {
                try await recorder.start(request)
                self.activeMode = .screen

                guard generation == self.startGeneration else {
                    if let result = try? await recorder.stop() {
                        try? FileManager.default.removeItem(at: result.url)
                    }
                    self.activeMode = nil
                    self.hud.hide()
                    return
                }

                self.isStopping = false
                self.hud.showRecording(startedAt: Date(), audio: effectiveAudio, on: screen)
                self.onRecordingStateChanged?(true)
                self.previousApp?.activate(options: [])
                self.previousApp = nil

                if microphoneDenied {
                    self.showMessage(
                        "麦克风未开启",
                        effectiveAudio.systemAudio
                            ? "本次录制只包含系统声音。可在系统设置 > 隐私与安全性 > 麦克风中允许 Swallow，然后重新录制。"
                            : "本次录制没有声音。可在系统设置 > 隐私与安全性 > 麦克风中允许 Swallow，然后重新录制。"
                    )
                }
            } catch {
                self.activeMode = nil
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

    func recordingSelectionDidRequestAudio(_ view: RecordingSelectionView) {
        guard !isStarting, !isRecording, !isStopping, !isPausing else { return }
        startAudio(on: view.screen)
    }

    // MARK: - Recording lifecycle

    private func stopRecording() async {
        guard let mode = activeMode, !isStopping, !isStarting, !isPausing, !isFinalizing else {
            return
        }
        isStopping = true
        hud.showSaving()

        do {
            let result: RecordingResult
            switch mode {
            case .screen:
                guard let recorder, recorder.isRecording else {
                    throw RecordingError.notRecording
                }
                result = try await recorder.stop()
            case .audio:
                guard let audioRecorder, audioRecorder.isRecording else {
                    throw RecordingError.notRecording
                }
                result = try await audioRecorder.stop()
                audioRecorder.onLevel = nil
            }
            activeMode = nil
            isStopping = false
            onRecordingStateChanged?(false)
            hud.showCompleted(result)
        } catch {
            activeMode = nil
            audioRecorder?.onLevel = nil
            isStopping = false
            if case RecordingError.notRecording = error {
                onRecordingStateChanged?(false)
                hud.hide()
                return
            }
            onRecordingStateChanged?(false)
            hud.showFailure(error.localizedDescription)
            showMessage("录制已结束，但保存失败", error.localizedDescription)
        }
    }

    func togglePause() {
        guard let mode = activeMode, isRecording, !isStarting, !isStopping, !isPausing,
              !isFinalizing else {
            return
        }
        isPausing = true
        Task { @MainActor in
            defer { self.isPausing = false }
            do {
                let paused: Bool
                switch mode {
                case .screen:
                    guard let recorder else { throw RecordingError.notRecording }
                    if recorder.isPaused {
                        try await recorder.resume()
                        paused = false
                    } else {
                        try await recorder.pause()
                        paused = true
                    }
                case .audio:
                    guard let audioRecorder else { throw RecordingError.notRecording }
                    if audioRecorder.isPaused {
                        try await audioRecorder.resume()
                        paused = false
                    } else {
                        try await audioRecorder.pause()
                        paused = true
                    }
                }
                self.hud.setPaused(paused)
            } catch {
                if !self.isRecording {
                    self.activeMode = nil
                    self.audioRecorder?.onLevel = nil
                    self.onRecordingStateChanged?(false)
                    self.hud.showFailure(error.localizedDescription)
                }
                self.showMessage(
                    "无法暂停或继续",
                    error.localizedDescription
                )
            }
        }
    }

    private func handleUnexpectedStop(result: RecordingResult?, error: Error) {
        let wasAudio = activeMode == .audio
        activeMode = nil
        isStopping = false
        isPausing = false
        audioRecorder?.onLevel = nil
        onRecordingStateChanged?(false)
        if let result {
            hud.showCompleted(result)
        } else {
            hud.showFailure(error.localizedDescription)
            showMessage(wasAudio ? "录音意外停止" : "录制意外停止", error.localizedDescription)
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
        let microphone = defaults.object(forKey: "recordingMicrophone") as? Bool ?? true
        return RecordingAudioOptions(systemAudio: system, microphone: microphone)
    }

    private func showMessage(_ title: String, _ detail: String) {
        onError?(title, detail)
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
