import AVFoundation
import ScreenCaptureKit

/// Starts and stops a screen recording, including system audio and/or microphone.
@MainActor
protocol ScreenRecordingProviding: AnyObject {
    var isRecording: Bool { get }
    var isPaused: Bool { get }
    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)? { get set }
    func start(_ request: RecordingRequest) async throws
    func pause() async throws
    func resume() async throws
    func stop() async throws -> RecordingResult
}

/// ScreenCaptureKit writes the movie for us, including the mixed audio track.
/// Requires macOS 15: SCRecordingOutput and microphone capture start there.
///
/// Pause is implemented with consecutive SCRecordingOutput segments on the same
/// stream. Removing an output finalizes that segment; adding a new output starts
/// the next one without interrupting screen capture. Segments are concatenated
/// when recording stops.
@available(macOS 15.0, *)
@MainActor
final class ScreenRecordingService: NSObject, ScreenRecordingProviding {

    private let permission: ScreenPermissionProviding
    private var stream: SCStream?
    private var currentOutput: SCRecordingOutput?
    private var currentSegmentURL: URL?
    private var segmentURLs: [URL] = []
    private var segmentDirectory: URL?
    private var nextSegmentIndex = 1
    private var outputURL: URL?
    private var finishWaiter: FinishWaiter?
    private var stopping = false
    private var hasStarted = false
    private var paused = false
    private var pendingOutputFailure: Error?

    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)?

    var isRecording: Bool {
        hasStarted && stream != nil
    }

    var isPaused: Bool {
        hasStarted && paused
    }

    init(permission: ScreenPermissionProviding = ScreenPermissionService()) {
        self.permission = permission
        super.init()
    }

    func start(_ request: RecordingRequest) async throws {
        guard !isRecording else { throw RecordingError.alreadyRecording }
        guard permission.isGranted else { throw RecordingError.noPermission }
        guard request.sourceRect.width >= 2, request.sourceRect.height >= 2 else {
            throw RecordingError.invalidSelection
        }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            if !permission.isGranted { throw RecordingError.noPermission }
            throw RecordingError.startFailed(error.localizedDescription)
        }

        guard let display = content.displays.first(where: { $0.displayID == request.displayID }) else {
            throw RecordingError.displayUnavailable
        }

        // Record the screen without Swallow's own selection chrome or HUD.
        let ownApplications = content.applications.filter {
            $0.processID == ProcessInfo.processInfo.processIdentifier
        }
        let filter: SCContentFilter
        if ownApplications.isEmpty {
            let ownWindows = content.windows.filter {
                $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
            }
            filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        } else {
            filter = SCContentFilter(
                display: display,
                excludingApplications: ownApplications,
                exceptingWindows: []
            )
        }

        let displayBounds = CGRect(
            x: 0,
            y: 0,
            width: CGFloat(display.width),
            height: CGFloat(display.height)
        )
        let source = request.sourceRect.intersection(displayBounds)
        guard source.width >= 2, source.height >= 2 else {
            throw RecordingError.invalidSelection
        }

        let scale = max(1, CGFloat(filter.pointPixelScale))
        let rawWidth = max(2, Int((source.width * scale).rounded(.down)))
        let rawHeight = max(2, Int((source.height * scale).rounded(.down)))
        let pixelWidth = max(2, rawWidth - (rawWidth % 2))
        let pixelHeight = max(2, rawHeight - (rawHeight % 2))

        let configuration = SCStreamConfiguration()
        configuration.width = pixelWidth
        configuration.height = pixelHeight
        configuration.sourceRect = source
        configuration.scalesToFit = false
        configuration.preservesAspectRatio = true
        configuration.captureResolution = .best
        configuration.queueDepth = 6
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.showsCursor = true
        configuration.capturesAudio = request.audio.systemAudio
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true
        configuration.captureMicrophone = request.audio.microphone
        if request.audio.microphone {
            configuration.microphoneCaptureDeviceID = AVCaptureDevice.default(for: .audio)?.uniqueID
        }

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Swallow-Segments-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw RecordingError.startFailed(error.localizedDescription)
        }

        self.stream = stream
        self.outputURL = request.outputURL
        self.segmentDirectory = directory
        self.segmentURLs = []
        self.nextSegmentIndex = 1
        self.currentOutput = nil
        self.currentSegmentURL = nil
        self.stopping = false
        self.hasStarted = false
        self.paused = false
        self.pendingOutputFailure = nil

        do {
            try addOutput(to: stream)
        } catch {
            cleanupSegments()
            cleanup()
            throw error
        }

        do {
            try await stream.startCapture()
        } catch {
            try? await stream.stopCapture()
            cleanupSegments()
            cleanup()
            throw RecordingError.startFailed(error.localizedDescription)
        }

        hasStarted = true
        stopping = false
        NSLog("Swallow recording started")
    }

    func pause() async throws {
        guard let stream, let output = currentOutput, hasStarted, !paused, !stopping else {
            throw RecordingError.notRecording
        }
        guard let segmentURL = currentSegmentURL else {
            throw RecordingError.outputMissing
        }

        let waiter = FinishWaiter()
        finishWaiter = waiter
        pendingOutputFailure = nil
        do {
            try stream.removeRecordingOutput(output)
        } catch {
            finishWaiter = nil
            throw RecordingError.stopFailed(error.localizedDescription)
        }

        do {
            try await waiter.wait(timeout: 30)
        } catch {
            finishWaiter = nil
            throw RecordingError.stopFailed(error.localizedDescription)
        }
        finishWaiter = nil
        if let error = pendingOutputFailure {
            pendingOutputFailure = nil
            throw RecordingError.stopFailed(error.localizedDescription)
        }

        segmentURLs.append(segmentURL)
        self.currentOutput = nil
        currentSegmentURL = nil
        paused = true
        NSLog("Swallow recording paused")
    }

    func resume() async throws {
        guard let stream, hasStarted, paused, !stopping else {
            throw RecordingError.notRecording
        }
        do {
            try addOutput(to: stream)
        } catch {
            throw RecordingError.startFailed(error.localizedDescription)
        }
        paused = false
        NSLog("Swallow recording resumed")
    }

    func stop() async throws -> RecordingResult {
        guard let stream, hasStarted, !stopping else {
            throw RecordingError.notRecording
        }
        stopping = true
        NSLog("Swallow recording stop requested")

        if currentOutput != nil, let segmentURL = currentSegmentURL {
            let waiter = FinishWaiter()
            finishWaiter = waiter
            var stopFailure: Error?
            do {
                try await stream.stopCapture()
            } catch {
                stopFailure = error
            }
            var finishFailure: Error?
            do {
                try await waiter.wait(timeout: 120)
            } catch {
                finishFailure = error
                NSLog("Swallow recording finish failed or timed out")
            }
            finishWaiter = nil
            segmentURLs.append(segmentURL)
            self.currentOutput = nil
            currentSegmentURL = nil
            if let finishFailure {
                cleanupSegments()
                cleanup()
                throw RecordingError.stopFailed(finishFailure.localizedDescription)
            }
            if let pending = pendingOutputFailure {
                cleanupSegments()
                cleanup()
                throw RecordingError.stopFailed(pending.localizedDescription)
            }
            if let stopFailure {
                cleanupSegments()
                cleanup()
                throw RecordingError.stopFailed(stopFailure.localizedDescription)
            }
        } else {
            try? await stream.stopCapture()
        }

        do {
            let result = try await mergeSegments()
            cleanupSegments()
            cleanup()
            return result
        } catch {
            cleanup()
            throw error
        }
    }

    private func addOutput(to stream: SCStream) throws {
        guard let directory = segmentDirectory else {
            throw RecordingError.startFailed("找不到临时录制目录")
        }
        let url = directory.appendingPathComponent("part-\(nextSegmentIndex).mp4")
        nextSegmentIndex += 1

        let outputConfiguration = SCRecordingOutputConfiguration()
        outputConfiguration.outputURL = url
        outputConfiguration.outputFileType = .mp4
        outputConfiguration.videoCodecType = .h264
        let output = SCRecordingOutput(configuration: outputConfiguration, delegate: self)
        do {
            try stream.addRecordingOutput(output)
        } catch {
            throw RecordingError.startFailed(error.localizedDescription)
        }
        currentOutput = output
        currentSegmentURL = url
        pendingOutputFailure = nil
    }

    private func mergeSegments() async throws -> RecordingResult {
        guard let outputURL else { throw RecordingError.outputMissing }
        let duration = try await RecordingFileMerger.merge(segmentURLs, to: outputURL)
        return RecordingResult(url: outputURL, duration: duration)
    }

    private func cleanup() {
        stream = nil
        currentOutput = nil
        currentSegmentURL = nil
        outputURL = nil
        finishWaiter = nil
        stopping = false
        hasStarted = false
        paused = false
        pendingOutputFailure = nil
    }

    private func cleanupSegments() {
        segmentURLs = []
        if let segmentDirectory {
            try? FileManager.default.removeItem(at: segmentDirectory)
        }
        segmentDirectory = nil
        nextSegmentIndex = 1
    }

    private func resolveFinish(_ result: Result<Void, Error>) {
        if let waiter = finishWaiter {
            waiter.resolve(result)
        } else if case .failure(let error) = result {
            pendingOutputFailure = error
        }
    }

    private func handleUnexpectedStop(_ error: Error, stopStream: Bool) {
        guard hasStarted, !stopping else { return }
        stopping = true

        let stream = self.stream
        let output = currentOutput
        let segmentURL = currentSegmentURL
        let waiter = output == nil ? nil : FinishWaiter()
        if let waiter {
            finishWaiter = waiter
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            if stopStream, let stream {
                try? await stream.stopCapture()
            }
            if let waiter, let segmentURL {
                try? await waiter.wait(timeout: 20)
                self.segmentURLs.append(segmentURL)
            }
            do {
                let result = try await self.mergeSegments()
                self.cleanupSegments()
                self.cleanup()
                self.onUnexpectedStop?(result, error)
            } catch {
                self.cleanupSegments()
                self.cleanup()
                self.onUnexpectedStop?(nil, error)
            }
        }
    }

    /// The system can end the recording output without the app calling stop()
    /// (for example from the system recording indicator). The movie is already
    /// finalized in that case; publish it instead of leaving the HUD recording.
    private func handleUnexpectedFinish() {
        guard hasStarted, !stopping, let segmentURL = currentSegmentURL else { return }
        stopping = true
        let stream = self.stream
        segmentURLs.append(segmentURL)
        currentOutput = nil
        currentSegmentURL = nil
        NSLog("Swallow recording output finished outside stop(); saving")

        Task { @MainActor [weak self] in
            guard let self else { return }
            if let stream {
                try? await stream.stopCapture()
            }
            do {
                let result = try await self.mergeSegments()
                self.cleanupSegments()
                self.cleanup()
                self.onUnexpectedStop?(result, RecordingError.recordingEnded)
            } catch {
                self.cleanupSegments()
                self.cleanup()
                self.onUnexpectedStop?(nil, error)
            }
        }
    }

    /// Diagnostic-only: remove the recording output without arming the normal
    /// finish waiter, to exercise the unexpected-recording-finish path.
    func stopStreamForDiagnostics() async {
        guard let stream else { return }
        try? await stream.stopCapture()
    }

    /// Diagnostic-only: remove the output while the stream is still running,
    /// matching a system-initiated recording stop.
    func removeRecordingOutputForDiagnostics() {
        guard let stream, let currentOutput else { return }
        try? stream.removeRecordingOutput(currentOutput)
    }
}

// MARK: - ScreenCaptureKit delegates

@available(macOS 15.0, *)
extension ScreenRecordingService: SCStreamDelegate {

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.hasStarted, !self.stopping else { return }
            self.handleUnexpectedStop(error, stopStream: false)
        }
    }
}

@available(macOS 15.0, *)
extension ScreenRecordingService: SCRecordingOutputDelegate {

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {}

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.pendingOutputFailure = error
            if self.finishWaiter != nil {
                self.resolveFinish(.failure(error))
            } else if self.hasStarted, !self.stopping {
                self.handleUnexpectedStop(error, stopStream: true)
            }
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            NSLog("Swallow recording output finished")
            if self.finishWaiter != nil {
                self.resolveFinish(.success(()))
            } else if self.hasStarted, !self.stopping {
                self.handleUnexpectedFinish()
            }
        }
    }
}

// MARK: - Finish handshake

/// Bridges the non-async SCRecordingOutput delegate callback into async stop().
@MainActor
private final class FinishWaiter {
    private var continuation: CheckedContinuation<Void, Error>?
    private var result: Result<Void, Error>?

    func wait(timeout: TimeInterval) async throws {
        if let result {
            return try result.get()
        }

        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let nanoseconds = UInt64(max(1, timeout) * 1_000_000_000)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: nanoseconds)
                self?.resolve(.failure(RecordingError.finishTimeout))
            }
        }
    }

    func resolve(_ result: Result<Void, Error>) {
        if let continuation {
            self.continuation = nil
            continuation.resume(with: result)
        } else {
            self.result = result
        }
    }
}
