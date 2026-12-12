import AppKit
import AVFoundation
import Darwin
import Carbon.HIToolbox

enum SelfTest {
    enum Mode {
        case render
        case overlay
    }

    @MainActor
    static func run(mode: Mode) {
        if mode == .overlay {
            _ = NSApplication.shared
        }
        guard let base = makeBaseImage(width: 1000, height: 700) else {
            print("selftest: unable to create base image")
            return
        }

        switch mode {
        case .render:
            let annotations: [Annotation] = [
                .rect(CGRect(x: 80, y: 110, width: 420, height: 230)),
                .ellipse(CGRect(x: 660, y: 120, width: 220, height: 150)),
                .arrow(from: CGPoint(x: 700, y: 330), to: CGPoint(x: 860, y: 430)),
                .pen(points: [
                    CGPoint(x: 120, y: 380),
                    CGPoint(x: 180, y: 420),
                    CGPoint(x: 240, y: 370),
                    CGPoint(x: 300, y: 430),
                    CGPoint(x: 360, y: 390)
                ]),
                .mosaic(CGRect(x: 100, y: 470, width: 460, height: 70)),
                .text("示例标注 Swallow", CGPoint(x: 640, y: 520))
            ]
            guard let output = AnnotationRenderer.render(
                baseCrop: base,
                annotations: annotations,
                pointSize: CGSize(width: 1000, height: 700)
            ) else {
                print("selftest: render failed")
                return
            }
            writePNG(output, to: "/tmp/swallow-selftest-render.png")
            print("selftest render: /tmp/swallow-selftest-render.png")

        case .overlay:
            guard let screen = NSScreen.main ?? NSScreen.screens.first else {
                print("selftest: no screen")
                return
            }
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            let container = CaptureOverlayContentView(
                frame: CGRect(x: 0, y: 0, width: 1000, height: 700),
                baseImage: base,
                screen: screen
            )
            window.contentView = container
            let view = container.canvas
            view.prepareForTest(
                selection: CGRect(x: 100, y: 80, width: 800, height: 540),
                annotations: [
                    .rect(CGRect(x: 30, y: 30, width: 320, height: 140)),
                    .ellipse(CGRect(x: 400, y: 40, width: 180, height: 110)),
                    .arrow(from: CGPoint(x: 600, y: 60), to: CGPoint(x: 760, y: 160)),
                    .pen(points: [
                        CGPoint(x: 60, y: 220),
                        CGPoint(x: 120, y: 260),
                        CGPoint(x: 180, y: 210),
                        CGPoint(x: 240, y: 270)
                    ]),
                    .mosaic(CGRect(x: 420, y: 300, width: 240, height: 80)),
                    .text("示例标注", CGPoint(x: 60, y: 330))
                ],
                tool: .rect
            )
            snapshot(view: container, window: window, path: "/tmp/swallow-selftest-overlay.png")

            let idleWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            let idleContainer = CaptureOverlayContentView(
                frame: CGRect(x: 0, y: 0, width: 1000, height: 700),
                baseImage: base,
                screen: screen
            )
            idleWindow.contentView = idleContainer
            snapshot(view: idleContainer, window: idleWindow, path: "/tmp/swallow-selftest-idle.png")

            let selectWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            let selectContainer = CaptureOverlayContentView(
                frame: CGRect(x: 0, y: 0, width: 1000, height: 700),
                baseImage: base,
                screen: screen
            )
            selectContainer.canvas.prepareSelectingForTest(selection: CGRect(x: 180, y: 140, width: 560, height: 380))
            selectWindow.contentView = selectContainer
            snapshot(view: selectContainer, window: selectWindow, path: "/tmp/swallow-selftest-select.png")

            runLongShotUI()
        }
    }

    @MainActor
    private static func runLongShotUI() {
        guard let image = makeScrollSource(width: 900, height: 3000) else {
            print("longui: image failed")
            return
        }
        let shot = LongShot(
            image: image,
            pointSize: CGSize(width: 450, height: 1500),
            warning: nil
        )
        let preview = ScrollCapturePreviewView(shot: shot)
        preview.frame = CGRect(x: 0, y: 0, width: 900, height: 700)
        preview.layoutSubtreeIfNeeded()
        snapshot(view: preview, path: "/tmp/swallow-selftest-longpreview.png")

        let warningShot = LongShot(
            image: image,
            pointSize: CGSize(width: 450, height: 1500),
            warning: "部分内容因滚动过快未拼接"
        )
        let warningPreview = ScrollCapturePreviewView(shot: warningShot)
        warningPreview.frame = CGRect(x: 0, y: 0, width: 900, height: 700)
        warningPreview.layoutSubtreeIfNeeded()
        snapshot(view: warningPreview, path: "/tmp/swallow-selftest-longpreview-warning.png")

        let hud = ScrollCaptureHUD(frame: CGRect(x: 0, y: 0, width: 340, height: 56))
        hud.setStatus("已拼合 1234 px · 继续向下滚动", warning: false)
        if let content = hud.contentView {
            content.frame = CGRect(x: 0, y: 0, width: 340, height: 56)
            content.layoutSubtreeIfNeeded()
            snapshot(view: content, path: "/tmp/swallow-selftest-hud.png")
        }

        if let content = hud.contentView {
            hud.setStatus("滚动过快，请慢一点或往回滚一些", warning: true)
            content.layoutSubtreeIfNeeded()
            snapshot(view: content, path: "/tmp/swallow-selftest-hud-warning.png")
        }
    }

    @MainActor
    static func runRecordingUITest() {
        _ = NSApplication.shared
        guard let base = makeBaseImage(width: 1000, height: 700),
              let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("recordingtest: unable to create UI fixture")
            return
        }

        let audio = RecordingAudioOptions(systemAudio: true, microphone: true)
        let content = RecordingSelectionContentView(
            frame: CGRect(x: 0, y: 0, width: 1000, height: 700),
            baseImage: base,
            screen: screen,
            audio: audio,
            coordinator: nil
        )
        content.selectionView.prepareForTest(
            selection: CGRect(x: 120, y: 100, width: 760, height: 500)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = content
        snapshot(view: content, window: window, path: "/tmp/swallow-selftest-recording.png")

        let defaultContent = RecordingSelectionContentView(
            frame: CGRect(x: 0, y: 0, width: 1000, height: 700),
            baseImage: base,
            screen: screen,
            audio: RecordingAudioOptions(systemAudio: true, microphone: false),
            coordinator: nil
        )
        defaultContent.selectionView.prepareForTest(
            selection: CGRect(x: 160, y: 120, width: 680, height: 440)
        )
        let defaultWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        defaultWindow.contentView = defaultContent
        snapshot(
            view: defaultContent,
            window: defaultWindow,
            path: "/tmp/swallow-selftest-recording-default.png"
        )

        let recordingHUD = RecordingHUDView(frame: .zero)
        recordingHUD.setRecording(startedAt: Date().addingTimeInterval(-12), audio: audio)
        recordingHUD.updateElapsed(12)
        let recordingSize = recordingHUD.preferredSize
        recordingHUD.frame = NSRect(origin: .zero, size: recordingSize)
        snapshot(view: recordingHUD, path: "/tmp/swallow-selftest-recording-hud.png")

        let completedHUD = RecordingHUDView(frame: .zero)
        completedHUD.setCompleted(duration: 32)
        completedHUD.setCompletedURL(URL(fileURLWithPath: "/tmp/swallow-recording.mp4"))
        let completedSize = completedHUD.preferredSize
        completedHUD.frame = NSRect(origin: .zero, size: completedSize)
        snapshot(view: completedHUD, path: "/tmp/swallow-selftest-recording-hud-completed.png")
    }

    @MainActor
    static func runHUDLayoutTest() {
        _ = NSApplication.shared
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            print("hudpaneltest: no screen")
            return
        }

        let hud = RecordingHUDController()
        let panel = hud.diagnosticPanel
        let view = hud.diagnosticHUDView
        let pump: (TimeInterval) -> Void = { interval in
            let deadline = Date().addingTimeInterval(interval)
            while Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        var failures: [String] = []

        func inspect(_ name: String, snapshotPath: String, requireStop: Bool = true) {
            pump(0.12)
            view.layoutSubtreeIfNeeded()
            let panelSize = panel.frame.size
            let contentSize = view.frame.size
            let stopFrame = view.diagnosticStopButtonFrame
            let trailingInset = view.bounds.maxX - stopFrame.maxX
            print(
                "hudpaneltest: \(name) panel=\(panelSize.width)x\(panelSize.height) "
                    + "content=\(contentSize.width)x\(contentSize.height) "
                    + "stop=\(stopFrame.origin.x),\(stopFrame.origin.y) "
                    + "\(stopFrame.width)x\(stopFrame.height) "
                    + "trailingInset=\(String(format: "%.1f", trailingInset))"
            )
            if panelSize.width != contentSize.width {
                failures.append("\(name): panel/content width mismatch")
            }
            if requireStop {
                if stopFrame.maxX > view.bounds.maxX - 9 {
                    failures.append("\(name): stop button is too close to the trailing edge")
                }
                if stopFrame.height > 30.5 || stopFrame.width > 30.5 {
                    failures.append("\(name): stop button is stretched")
                }
            }
            snapshot(view: view, window: panel, path: snapshotPath)
        }

        // First recording: the exact state that was clipped before.
        hud.showRecording(
            startedAt: Date().addingTimeInterval(-12),
            audio: RecordingAudioOptions(systemAudio: true, microphone: true),
            on: screen
        )
        inspect(
            "first",
            snapshotPath: "/tmp/swallow-selftest-hud-panel-first.png"
        )

        hud.setPaused(true)
        inspect(
            "paused",
            snapshotPath: "/tmp/swallow-selftest-hud-panel-paused.png"
        )
        hud.setPaused(false)

        hud.showCompleted(
            RecordingResult(
                url: URL(fileURLWithPath: "/tmp/swallow-hud-layout.mp4"),
                duration: 32
            )
        )
        inspect(
            "completed",
            snapshotPath: "/tmp/swallow-selftest-hud-panel-completed.png",
            requireStop: false
        )

        // Reproduce the completed -> recording transition from a previous run.
        hud.showRecording(
            startedAt: Date().addingTimeInterval(-12),
            audio: RecordingAudioOptions(systemAudio: true, microphone: true),
            on: screen
        )
        inspect(
            "recording-after-completed",
            snapshotPath: "/tmp/swallow-selftest-hud-panel-recording.png"
        )

        hud.showAudioRecording(startedAt: Date().addingTimeInterval(-12), on: screen)
        for index in 0..<44 {
            hud.updateAudioLevel(Float((index % 11) + 1) / 12)
        }
        inspect(
            "audio",
            snapshotPath: "/tmp/swallow-selftest-hud-panel-audio.png"
        )
        hud.setPaused(true)
        inspect(
            "audio-paused",
            snapshotPath: "/tmp/swallow-selftest-hud-panel-audio-paused.png"
        )
        hud.hide()

        if failures.isEmpty {
            print("hudpaneltest: PASS")
        } else {
            for failure in failures {
                print("hudpaneltest: FAIL \(failure)")
            }
        }
    }

    @MainActor
    static func runAudioTest() {
        _ = NSApplication.shared
        let permission = MicrophonePermissionService()
        print("audiotest: microphone=\(permission.status)")
        guard permission.status == .authorized else {
            print("audiotest: skipped (microphone not authorized)")
            return
        }

        let url = URL(fileURLWithPath: "/tmp/swallow-audio-test.m4a")
        try? FileManager.default.removeItem(at: url)
        let service = AudioRecordingService()
        var levels: [Float] = []
        service.onLevel = { level in levels.append(level) }
        var finished = false

        Task { @MainActor in
            defer { finished = true }
            do {
                try await service.start(AudioRecordingRequest(outputURL: url))
                try await Task.sleep(nanoseconds: 1_200_000_000)
                try await service.pause()
                try await Task.sleep(nanoseconds: 500_000_000)
                try await service.resume()
                try await Task.sleep(nanoseconds: 700_000_000)
                let result = try await service.stop()
                let attributes = try? FileManager.default.attributesOfItem(atPath: result.url.path)
                let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
                print(
                    "audiotest: url=\(result.url.path) "
                        + "duration=\(String(format: "%.1f", result.duration)) "
                        + "bytes=\(size) levels=\(levels.count) "
                        + "peak=\(String(format: "%.2f", levels.max() ?? 0))"
                )
            } catch {
                print("audiotest: failed: \(error.localizedDescription)")
            }
        }

        let deadline = Date().addingTimeInterval(10)
        while !finished, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        if !finished {
            print("audiotest: timed out")
        }
    }

    @MainActor
    static func runMergeTest() {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: "/tmp/swallow-merge-test", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            print("mergetest: setup failed: \(error.localizedDescription)")
            return
        }
        let first = directory.appendingPathComponent("part-1.mp4")
        let second = directory.appendingPathComponent("part-2.mp4")
        let output = directory.appendingPathComponent("merged.mp4")
        var finished = false

        Task {
            defer { finished = true }
            do {
                try await makeTestVideo(at: first, shade: 0x20)
                try await makeTestVideo(at: second, shade: 0xA0)
                let duration = try await RecordingFileMerger.merge([first, second], to: output)
                let asset = AVURLAsset(url: output)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                let attributes = try? FileManager.default.attributesOfItem(atPath: output.path)
                let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
                print(
                    "mergetest: duration=\(String(format: "%.2f", duration)) "
                        + "videoTracks=\(tracks.count) bytes=\(size) output=\(output.path)"
                )
            } catch {
                print("mergetest: failed: \(error.localizedDescription)")
            }
        }

        let deadline = Date().addingTimeInterval(30)
        while !finished, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        if !finished {
            print("mergetest: timed out")
        }
    }

    private static func makeTestVideo(at url: URL, shade: UInt8) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let width = 160
        let height = 120
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attributes
        )
        guard writer.canAdd(input) else {
            throw NSError(domain: "mergetest", code: 1, userInfo: [NSLocalizedDescriptionKey: "cannot add writer input"])
        }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "mergetest", code: 2, userInfo: [NSLocalizedDescriptionKey: "writer did not start"])
        }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else {
            throw NSError(domain: "mergetest", code: 3, userInfo: [NSLocalizedDescriptionKey: "no pixel buffer pool"])
        }

        for frame in 0..<30 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
                  let buffer else {
                throw NSError(domain: "mergetest", code: 4, userInfo: [NSLocalizedDescriptionKey: "cannot create pixel buffer"])
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                let bytes = CVPixelBufferGetBytesPerRow(buffer) * CVPixelBufferGetHeight(buffer)
                memset(base, Int32(shade), bytes)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)) else {
                throw writer.error ?? NSError(domain: "mergetest", code: 5, userInfo: [NSLocalizedDescriptionKey: "cannot append frame"])
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            throw writer.error ?? NSError(domain: "mergetest", code: 6, userInfo: [NSLocalizedDescriptionKey: "writer did not complete"])
        }
    }

    @MainActor
    static func runRecoveryTest() {
        let directory = URL(fileURLWithPath: "/tmp/swallow-recovery-test", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            print("recoverytest: setup failed: \(error.localizedDescription)")
            return
        }

        let first = directory.appendingPathComponent("part-1.mp4")
        let second = directory.appendingPathComponent("part-2.mp4")
        let output = directory.appendingPathComponent("Movies/Swallow/final.mp4")
        do {
            try Data("first".utf8).write(to: first)
            try Data("second".utf8).write(to: second)
            try FileManager.default.createDirectory(
                at: output.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            print("recoverytest: setup failed: \(error.localizedDescription)")
            return
        }

        let result = RecordingRecovery.preserve(
            [first, second],
            near: output,
            fallbackDirectory: nil
        )
        let parts = (try? FileManager.default.contentsOfDirectory(
            at: result.folder ?? directory,
            includingPropertiesForKeys: nil
        )) ?? []
        let passed = result.savedCount == 2
            && result.remaining.isEmpty
            && result.folder != nil
            && parts.count == 2
            && !FileManager.default.fileExists(atPath: first.path)
        print(
            "recoverytest: saved=\(result.savedCount) remaining=\(result.remaining.count) "
                + "folder=\(result.folder?.path ?? "nil") parts=\(parts.count) "
                + "sourceMoved=\(!FileManager.default.fileExists(atPath: first.path)) "
                + (passed ? "PASS" : "FAIL")
        )
    }

    @MainActor
    static func runAlertTest() {
        _ = NSApplication.shared
        AppAlertController.shared.show(
            title: "无法开始录制",
            message: "屏幕与系统音频录制权限未开启。请先在系统设置中允许 Swallow，然后重启应用。截图和快捷键不会被这个提示阻塞。"
        )
        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        guard let panel = NSApp.windows.first(where: { $0.isVisible && $0.title == "Swallow" }),
              let content = panel.contentView else {
            print("alerttest: panel not found")
            return
        }
        snapshot(view: content, path: "/tmp/swallow-selftest-alert.png")
        panel.orderOut(nil)
        print("alerttest: modal=\(NSApp.modalWindow != nil)")
    }

    /// Live ScreenCaptureKit exercise of a recording that ends outside stop().
    @MainActor
    static func runUnexpectedRecordingTest() {
        _ = NSApplication.shared
        print("unexpectedtest: screenRecording=\(ScreenPermissionService().isGranted)")
        guard ScreenPermissionService().isGranted else { return }

        guard #available(macOS 15.0, *) else {
            print("unexpectedtest: requires macOS 15")
            return
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else {
            print("unexpectedtest: no display")
            return
        }

        let pointSize = screen.frame.size
        let width = min(640, pointSize.width - 40)
        let height = min(360, pointSize.height - 40)
        let rect = CGRect(
            x: (pointSize.width - width) / 2,
            y: (pointSize.height - height) / 2,
            width: width,
            height: height
        )
        let url = URL(fileURLWithPath: "/tmp/swallow-unexpectedtest.mp4")
        try? FileManager.default.removeItem(at: url)

        let recorder = ScreenRecordingService()
        var finished = false
        var result: RecordingResult?
        var failure: Error?

        recorder.onUnexpectedStop = { unexpectedResult, unexpectedError in
            result = unexpectedResult
            failure = unexpectedError
            finished = true
        }

        Task { @MainActor in
            do {
                let request = RecordingRequest(
                    displayID: displayID,
                    sourceRect: rect,
                    outputURL: url,
                    audio: RecordingAudioOptions(systemAudio: true, microphone: false)
                )
                try await recorder.start(request)
                try await Task.sleep(nanoseconds: 2_000_000_000)
                print("unexpectedtest: removing recording output without stop()")
                recorder.removeRecordingOutputForDiagnostics()
            } catch {
                failure = error
                finished = true
            }
        }

        let deadline = Date().addingTimeInterval(35)
        while !finished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }

        guard finished else {
            print("unexpectedtest: timed out")
            return
        }
        if let result {
            let asset = AVURLAsset(url: result.url)
            Task { @MainActor in
                do {
                    let duration = try await asset.load(.duration)
                    let videoTracks = try await asset.loadTracks(withMediaType: .video)
                    let audioTracks = try await asset.loadTracks(withMediaType: .audio)
                    print("unexpectedtest: url=\(result.url.path) seconds=\(String(format: "%.1f", CMTimeGetSeconds(duration))) videoTracks=\(videoTracks.count) audioTracks=\(audioTracks.count)")
                } catch {
                    print("unexpectedtest: probe failed: \(error.localizedDescription)")
                }
                exit(0)
            }
            let probeDeadline = Date().addingTimeInterval(15)
            while Date() < probeDeadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
        } else {
            print("unexpectedtest: no result: \(failure?.localizedDescription ?? "unknown")")
        }
    }

    /// Live ScreenCaptureKit exercise. Requires Screen & System Audio Recording.
    @MainActor
    static func runRecordingTest() {
        _ = NSApplication.shared
        print("recordtest: screenRecording=\(ScreenPermissionService().isGranted)")
        guard ScreenPermissionService().isGranted else { return }

        guard #available(macOS 15.0, *) else {
            print("recordtest: requires macOS 15")
            return
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value else {
            print("recordtest: no display")
            return
        }

        let pointSize = screen.frame.size
        let width = min(640, pointSize.width - 40)
        let height = min(360, pointSize.height - 40)
        let rect = CGRect(
            x: (pointSize.width - width) / 2,
            y: (pointSize.height - height) / 2,
            width: width,
            height: height
        )
        let url = URL(fileURLWithPath: "/tmp/swallow-recordtest.mp4")
        try? FileManager.default.removeItem(at: url)

        let recorder = ScreenRecordingService()
        var finished = false
        let wantsMicrophone = CommandLine.arguments.contains("--mic")

        Task { @MainActor in
            defer { finished = true }
            do {
                var useMicrophone = wantsMicrophone
                if wantsMicrophone {
                    let granted = await MicrophonePermissionService().request()
                    print("recordtest: microphonePermission=\(granted)")
                    useMicrophone = granted
                }
                let request = RecordingRequest(
                    displayID: displayID,
                    sourceRect: rect,
                    outputURL: url,
                    audio: RecordingAudioOptions(systemAudio: true, microphone: useMicrophone)
                )
                try await recorder.start(request)
                try await Task.sleep(nanoseconds: 2_000_000_000)
                let result = try await recorder.stop()
                let asset = AVURLAsset(url: result.url)
                let duration = try await asset.load(.duration)
                let videoTracks = try await asset.loadTracks(withMediaType: .video)
                let audioTracks = try await asset.loadTracks(withMediaType: .audio)
                let attributes = try? FileManager.default.attributesOfItem(atPath: result.url.path)
                let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
                var peak: Float = 0
                if let audioFile = try? AVAudioFile(forReading: result.url),
                   let buffer = AVAudioPCMBuffer(
                       pcmFormat: audioFile.processingFormat,
                       frameCapacity: AVAudioFrameCount(max(1, audioFile.length))
                   ) {
                    try? audioFile.read(into: buffer)
                    if let channels = buffer.floatChannelData {
                        for channel in 0..<Int(buffer.format.channelCount) {
                            for frame in 0..<Int(buffer.frameLength) {
                                peak = max(peak, abs(channels[channel][frame]))
                            }
                        }
                    }
                }
                print("recordtest: url=\(result.url.path) seconds=\(String(format: "%.1f", CMTimeGetSeconds(duration))) bytes=\(size) videoTracks=\(videoTracks.count) audioTracks=\(audioTracks.count) audioPeak=\(String(format: "%.3f", peak))")
            } catch {
                print("recordtest: failed: \(error.localizedDescription)")
            }
        }

        let deadline = Date().addingTimeInterval(40)
        while !finished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        if !finished {
            print("recordtest: timed out")
        }
    }

    @MainActor
    private static func snapshot(view: NSView, window: NSWindow, path: String) {
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        snapshot(view: view, path: path)
    }

    @MainActor
    private static func snapshot(view: NSView, path: String) {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            print("selftest: cache bitmap failed")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            print("selftest: png failed")
            return
        }
        let url = URL(fileURLWithPath: path)
        try? png.write(to: url)
        print("selftest snapshot: \(url.path)")
    }

    private static let captureTestLog = URL(fileURLWithPath: "/tmp/swallow-capture-test.log")

    private static func captureLog(_ message: String) {
        print(message)
        let line = message + "\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: captureTestLog) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: captureTestLog)
        }
    }

    @MainActor
    static func runCaptureTest() {
        try? FileManager.default.removeItem(at: Self.captureTestLog)
        guard ScreenPermissionService().isGranted else {
            captureLog("capture-test: screenRecording=false")
            return
        }
        let screens = NSScreen.screens
        let ids = screens.compactMap {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        }
        var images: [CGDirectDisplayID: CGImage] = [:]
        var failure: String?
        var finished = false
        Task {
            do {
                images = try await ScreenCaptureService().capture(displayIDs: ids)
            } catch {
                failure = error.localizedDescription
            }
            finished = true
        }
        let deadline = Date().addingTimeInterval(20)
        while !finished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        if let failure {
            captureLog("capture-test: failed: \(failure)")
            return
        }
        for screen in screens {
            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            captureLog("screen id=\(id) points=\(Int(screen.frame.width))x\(Int(screen.frame.height)) scale=\(screen.backingScaleFactor)")
            if let image = images[id] {
                // Dimensions only: never persist full-display pixels to predictable temp paths.
                captureLog("  captured=\(image.width)x\(image.height)")
            } else {
                captureLog("  captured=nil")
            }
        }
    }

    @MainActor
    static func runDiagnostics() {
        _ = NSApplication.shared
        print("bundle=\(Bundle.main.bundleURL.path)")
        print("screenRecording=\(ScreenPermissionService().isGranted)")
        for screen in NSScreen.screens {
            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            print("screen id=\(id) frame=\(screen.frame) scale=\(screen.backingScaleFactor)")
        }
        let hotKey = GlobalHotKey()
        let combinations: [(String, UInt32, UInt32)] = [
            ("⌥⌘A", UInt32(kVK_ANSI_A), UInt32(cmdKey | optionKey)),
            ("⌃⌘A", UInt32(kVK_ANSI_A), UInt32(cmdKey | controlKey)),
            ("⌥⇧A", UInt32(kVK_ANSI_A), UInt32(optionKey | shiftKey))
        ]
        for combination in combinations {
            let ok = hotKey.register(keyCode: combination.1, modifiers: combination.2)
            print("hotkey \(combination.0)=\(ok)")
            hotKey.unregister()
        }

        let recordingHotKey = GlobalHotKey(id: 2)
        let recordingOK = recordingHotKey.register(
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: UInt32(cmdKey | optionKey)
        )
        print("hotkey ⌥⌘R=\(recordingOK)")
        recordingHotKey.unregister()

        let screenshotTogether = GlobalHotKey(id: 1)
        let recordingTogether = GlobalHotKey(id: 2)
        let togetherScreenshot = screenshotTogether.register(
            keyCode: UInt32(kVK_ANSI_A),
            modifiers: UInt32(cmdKey | optionKey)
        )
        let togetherRecording = recordingTogether.register(
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: UInt32(cmdKey | optionKey)
        )
        print("hotkey simultaneous ⌥⌘A=\(togetherScreenshot) ⌥⌘R=\(togetherRecording)")
        screenshotTogether.unregister()
        recordingTogether.unregister()

        testHotKeyDispatch()
    }

    @MainActor
    private static func testHotKeyDispatch() {
        final class Counter {
            var screenshot = 0
            var recording = 0
        }
        let counter = Counter()
        let screenshotKey = GlobalHotKey(id: 1)
        let recordingKey = GlobalHotKey(id: 2)
        screenshotKey.setHandler { counter.screenshot += 1 }
        recordingKey.setHandler { counter.recording += 1 }

        let screenshotOK = screenshotKey.register(
            keyCode: UInt32(kVK_ANSI_A),
            modifiers: UInt32(cmdKey | optionKey)
        )
        let recordingOK = recordingKey.register(
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: UInt32(cmdKey | optionKey)
        )
        guard screenshotOK, recordingOK else {
            print("hotkey dispatch: registration failed")
            screenshotKey.unregister()
            recordingKey.unregister()
            return
        }

        postSyntheticHotKey(id: 1)
        postSyntheticHotKey(id: 2)
        let deadline = Date().addingTimeInterval(0.5)
        while Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        print("hotkey dispatch screenshot=\(counter.screenshot) recording=\(counter.recording)")

        screenshotKey.unregister()
        recordingKey.unregister()
    }

    private static func postSyntheticHotKey(id: UInt32) {
        var event: EventRef?
        let createStatus = CreateEvent(
            nil,
            OSType(kEventClassKeyboard),
            UInt32(kEventHotKeyPressed),
            GetCurrentEventTime(),
            EventAttributes(kEventAttributeNone),
            &event
        )
        guard createStatus == noErr, let event else {
            print("hotkey dispatch: create event failed (\(createStatus))")
            return
        }
        defer { ReleaseEvent(event) }

        var hotKeyID = EventHotKeyID(signature: GlobalHotKey.signature, id: id)
        let setStatus = SetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            MemoryLayout<EventHotKeyID>.size,
            &hotKeyID
        )
        guard setStatus == noErr else {
            print("hotkey dispatch: set parameter failed (\(setStatus))")
            return
        }
        let sendStatus = SendEventToEventTarget(event, GetApplicationEventTarget())
        if sendStatus != noErr {
            print("hotkey dispatch: send failed (\(sendStatus))")
        }
    }

    @MainActor
    static func runOCRTest() {
        guard let base = makeBaseImage(width: 1000, height: 700) else {
            print("ocrtest: unable to create base image")
            return
        }
        let crop = CGRect(x: 60, y: 430, width: 520, height: 170)
        guard let image = base.cropping(to: crop) else {
            print("ocrtest: unable to crop")
            return
        }
        var result: String?
        var finished = false
        OCRService().recognize(in: image) { text in
            result = text
            finished = true
        }
        let deadline = Date().addingTimeInterval(15)
        while !finished && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        print("ocrtest:\n\(result ?? "<no result>")")
    }

    @MainActor
    private static func makeBaseImage(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        let size = CGSize(width: width, height: height)

        let colors = [
            CGColor(srgbRed: 0.10, green: 0.14, blue: 0.20, alpha: 1),
            CGColor(srgbRed: 0.19, green: 0.30, blue: 0.41, alpha: 1)
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: size.width, y: size.height),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        // Fake menu bar.
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.07, blue: 0.10, alpha: 0.75))
        ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: 38))
        AnnotationRenderer.drawText(
            "Swallow · 截图小工具",
            at: CGPoint(x: 20, y: 9),
            fontSize: 15,
            color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.9),
            in: ctx
        )

        // Card.
        let card = CGRect(x: 60, y: 90, width: 520, height: 300)
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.99, blue: 1, alpha: 1))
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: 16, cornerHeight: 16, transform: nil))
        ctx.fillPath()
        AnnotationRenderer.drawText(
            "截图编辑器",
            at: CGPoint(x: card.minX + 28, y: card.minY + 28),
            fontSize: 26,
            color: CGColor(srgbRed: 0.10, green: 0.13, blue: 0.18, alpha: 1),
            in: ctx
        )
        AnnotationRenderer.drawText(
            "矩形 · 椭圆 · 箭头 · 画笔 · 马赛克 · 文字",
            at: CGPoint(x: card.minX + 28, y: card.minY + 78),
            fontSize: 15,
            color: CGColor(srgbRed: 0.36, green: 0.42, blue: 0.50, alpha: 1),
            in: ctx
        )
        for index in 0..<4 {
            let line = CGRect(x: card.minX + 28, y: card.minY + 118 + CGFloat(index) * 34, width: 300 - CGFloat(index) * 36, height: 10)
            ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.89, blue: 0.93, alpha: 1))
            ctx.addPath(CGPath(roundedRect: line, cornerWidth: 5, cornerHeight: 5, transform: nil))
            ctx.fillPath()
        }

        // Swatches.
        let swatchColors: [CGColor] = [
            CGColor(srgbRed: 1.0, green: 0.23, blue: 0.18, alpha: 1),
            CGColor(srgbRed: 1.0, green: 0.62, blue: 0.10, alpha: 1),
            CGColor(srgbRed: 0.20, green: 0.78, blue: 0.45, alpha: 1),
            CGColor(srgbRed: 0.20, green: 0.55, blue: 1.0, alpha: 1),
            CGColor(srgbRed: 0.68, green: 0.36, blue: 0.95, alpha: 1)
        ]
        for (index, color) in swatchColors.enumerated() {
            let rect = CGRect(x: 640, y: 90 + CGFloat(index) * 58, width: 300, height: 44)
            ctx.setFillColor(color)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 12, cornerHeight: 12, transform: nil))
            ctx.fillPath()
        }

        // Sensitive-looking text block for mosaic.
        let panel = CGRect(x: 60, y: 430, width: 520, height: 170)
        ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 1))
        ctx.addPath(CGPath(roundedRect: panel, cornerWidth: 14, cornerHeight: 14, transform: nil))
        ctx.fillPath()
        AnnotationRenderer.drawText(
            "账号：demo@example.com",
            at: CGPoint(x: panel.minX + 26, y: panel.minY + 24),
            fontSize: 17,
            color: CGColor(srgbRed: 0.20, green: 0.24, blue: 0.30, alpha: 1),
            in: ctx
        )
        AnnotationRenderer.drawText(
            "密码：12345678  ·  密钥：MNSH-8842-XK",
            at: CGPoint(x: panel.minX + 26, y: panel.minY + 66),
            fontSize: 17,
            color: CGColor(srgbRed: 0.20, green: 0.24, blue: 0.30, alpha: 1),
            in: ctx
        )
        AnnotationRenderer.drawText(
            "马赛克覆盖此区域以验证像素化效果",
            at: CGPoint(x: panel.minX + 26, y: panel.minY + 112),
            fontSize: 15,
            color: CGColor(srgbRed: 0.52, green: 0.57, blue: 0.64, alpha: 1),
            in: ctx
        )

        // Footer.
        AnnotationRenderer.drawText(
            "拖动选择 · 标注 · 复制 / 保存 / 贴图 / 识别文字",
            at: CGPoint(x: 640, y: 620),
            fontSize: 14,
            color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.75),
            in: ctx
        )

        return ctx.makeImage()
    }

    private static func writePNG(_ image: CGImage, to path: String) {
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
    }
}

extension SelfTest {
    /// Headless exercise of the scrolling stitcher with synthetic frames.
    @MainActor
    static func runScrollTest() {
        let width = 900
        let height = 4500
        let frameHeight = 700
        guard let source = makeScrollSource(width: width, height: height) else {
            print("scrolltest: source image failed")
            return
        }
        let offsets = [0, 380, 760, 1140, 1520, 1900, 2280, 2660, 3040, 3420, 3800]
        var frames: [CGImage] = []
        for offset in offsets {
            guard let frame = source.cropping(to: CGRect(x: 0, y: offset, width: width, height: frameHeight)) else {
                print("scrolltest: crop failed at \(offset)")
                return
            }
            frames.append(frame)
        }
        writePNG(frames[0], to: "/tmp/swallow-scroll-frame0.png")
        writePNG(frames[1], to: "/tmp/swallow-scroll-frame1.png")
        guard let stitcher = ScrollStitcher(frame: frames[0]) else {
            print("scrolltest: stitcher init failed")
            return
        }
        for (index, frame) in frames.enumerated().dropFirst() {
            let result = stitcher.addFrame(frame)
            print("scrolltest frame \(index): \(result) total=\(stitcher.totalPixelHeight)")
        }
        let duplicate = stitcher.addFrame(frames.last!)
        print("scrolltest duplicate: \(duplicate)")
        print("scrolltest hadGap=\(stitcher.hadGap) appendedFrames=\(stitcher.appendedFrames)")

        guard let stitched = stitcher.makeImage() else {
            print("scrolltest: makeImage failed")
            return
        }
        let expectedHeight = offsets.last! + frameHeight
        print("scrolltest stitched=\(stitched.width)x\(stitched.height) expectedHeight=\(expectedHeight)")

        if let expected = source.cropping(to: CGRect(x: 0, y: 0, width: width, height: expectedHeight)),
           let diff = imageDiff(stitched, expected) {
            print("scrolltest diff mean=\(String(format: "%.3f", diff.mean)) max=\(diff.max) mismatched=\(diff.mismatched)/\(width * expectedHeight)")
        }
        writePNG(stitched, to: "/tmp/swallow-selftest-scroll.png")
        print("scrolltest image: /tmp/swallow-selftest-scroll.png")

        // Small, frequent scroll steps (the common trackpad case).
        if let smallSource = makeScrollSource(width: 900, height: 1400) {
            let smallFrameHeight = 500
            let smallOffsets = [0, 40, 95, 160, 240, 330]
            var smallFrames: [CGImage] = []
            for offset in smallOffsets {
                if let frame = smallSource.cropping(to: CGRect(x: 0, y: offset, width: 900, height: smallFrameHeight)) {
                    smallFrames.append(frame)
                }
            }
            if smallFrames.count == smallOffsets.count, let smallStitcher = ScrollStitcher(frame: smallFrames[0]) {
                for frame in smallFrames.dropFirst() {
                    print("scrolltest small: \(smallStitcher.addFrame(frame)) total=\(smallStitcher.totalPixelHeight)")
                }
                let expected = smallOffsets.last! + smallFrameHeight
                if let smallStitched = smallStitcher.makeImage(),
                   let smallExpected = smallSource.cropping(to: CGRect(x: 0, y: 0, width: 900, height: expected)),
                   let diff = imageDiff(smallStitched, smallExpected) {
                    print("scrolltest small: height=\(smallStitched.height) expected=\(expected) diff=\(String(format: "%.3f", diff.mean)) mismatched=\(diff.mismatched)")
                }
            }
        }

        // A jump larger than the frame must be rejected rather than silently
        // stitching unrelated content.
        if let jumpStart = source.cropping(to: CGRect(x: 0, y: 0, width: width, height: frameHeight)),
           let jumpEnd = source.cropping(to: CGRect(x: 0, y: 2000, width: width, height: frameHeight)),
           let jumpStitcher = ScrollStitcher(frame: jumpStart) {
            let result = jumpStitcher.addFrame(jumpEnd)
            print("scrolltest jump(2000): \(result) total=\(jumpStitcher.totalPixelHeight)")
        }
    }

    @MainActor
    private static func makeScrollSource(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setFillColor(CGColor(srgbRed: 0.07, green: 0.09, blue: 0.13, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> UInt64 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed
        }

        let block = 10
        var y = 0
        while y < height {
            var x = 0
            while x < width {
                let r = Double(next() % 255) / 255.0
                let g = Double(next() % 255) / 255.0
                let b = Double(next() % 255) / 255.0
                ctx.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1))
                ctx.fill(CGRect(x: x, y: y, width: block, height: block))
                x += block
            }
            y += block
        }

        // Large labels make seams and duplicated regions obvious by eye.
        for labelY in stride(from: 40, to: height - 60, by: 300) {
            ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.72))
            ctx.fill(CGRect(x: 40, y: labelY - 10, width: 360, height: 44))
            AnnotationRenderer.drawText(
                "长截图测试 · 第 \(labelY) 行",
                at: CGPoint(x: 52, y: labelY + 2),
                fontSize: 22,
                color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                in: ctx
            )
        }
        return ctx.makeImage()
    }

    private static func imageDiff(_ a: CGImage, _ b: CGImage) -> (mean: Double, max: Int, mismatched: Int)? {
        guard a.width == b.width, a.height == b.height else { return nil }
        guard let ap = rgba(a), let bp = rgba(b) else { return nil }
        var sum = 0
        var maxDiff = 0
        var mismatched = 0
        var index = 0
        while index < min(ap.count, bp.count) {
            for channel in 0..<3 {
                let d = abs(Int(ap[index + channel]) - Int(bp[index + channel]))
                sum += d
                maxDiff = max(maxDiff, d)
                if d > 3 { mismatched += 1 }
            }
            index += 4
        }
        let count = max(1, a.width * a.height * 3)
        return (Double(sum) / Double(count), maxDiff, mismatched)
    }

    private static func rgba(_ image: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ok = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.translateBy(x: 0, y: CGFloat(image.height))
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return ok ? pixels : nil
    }
}
