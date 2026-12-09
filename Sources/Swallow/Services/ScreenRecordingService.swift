import AVFoundation
import ScreenCaptureKit

/// Starts and stops a screen recording, including system audio and/or microphone.
@MainActor
protocol ScreenRecordingProviding: AnyObject {
    var isRecording: Bool { get }
    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)? { get set }
    func start(_ request: RecordingRequest) async throws
    func stop() async throws -> RecordingResult
}

/// ScreenCaptureKit writes the movie for us, including the mixed audio track.
/// Requires macOS 15: SCRecordingOutput and microphone capture start there.
@available(macOS 15.0, *)
@MainActor
final class ScreenRecordingService: NSObject, ScreenRecordingProviding {

    private let permission: ScreenPermissionProviding
    private var stream: SCStream?
    private var recordingOutput: SCRecordingOutput?
    private var outputURL: URL?
    private var finishWaiter: FinishWaiter?
    private var stopping = false
    private var hasStarted = false
    private var pendingOutputFailure: Error?

    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)?

    var isRecording: Bool {
        hasStarted && stream != nil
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

        let outputConfiguration = SCRecordingOutputConfiguration()
        outputConfiguration.outputURL = request.outputURL
        outputConfiguration.outputFileType = .mp4
        outputConfiguration.videoCodecType = .h264
        let output = SCRecordingOutput(configuration: outputConfiguration, delegate: self)

        do {
            try stream.addRecordingOutput(output)
        } catch {
            try? FileManager.default.removeItem(at: request.outputURL)
            throw RecordingError.startFailed(error.localizedDescription)
        }

        self.stream = stream
        self.recordingOutput = output
        self.outputURL = request.outputURL
        self.stopping = false
        self.hasStarted = false
        self.pendingOutputFailure = nil

        do {
            try await stream.startCapture()
        } catch {
            try? stream.removeRecordingOutput(output)
            try? await stream.stopCapture()
            cleanup()
            try? FileManager.default.removeItem(at: request.outputURL)
            throw RecordingError.startFailed(error.localizedDescription)
        }

        hasStarted = true
        stopping = false
        NSLog("Swallow recording started")
    }

    func stop() async throws -> RecordingResult {
        guard let stream, let output = recordingOutput, hasStarted else {
            throw RecordingError.notRecording
        }
        guard !stopping else {
            throw RecordingError.notRecording
        }
        stopping = true
        NSLog("Swallow recording stop requested")

        let duration = Self.seconds(from: output.recordedDuration)
        let url = outputURL
        let waiter = FinishWaiter()
        finishWaiter = waiter

        var stopFailure: Error?
        do {
            try await stream.stopCapture()
        } catch {
            stopFailure = error
        }

        var finishFailure: Error?
        var finishSucceeded = false
        do {
            try await waiter.wait(timeout: 120)
            finishSucceeded = true
        } catch {
            finishFailure = error
            NSLog("Swallow recording finish failed or timed out")
        }

        let pending = pendingOutputFailure
        cleanup()

        if finishSucceeded, pending == nil, let result = makeResult(url: url, duration: duration) {
            return result
        }
        if let failure = finishFailure ?? pending {
            throw RecordingError.stopFailed(failure.localizedDescription)
        }
        if let stopFailure {
            throw RecordingError.stopFailed(stopFailure.localizedDescription)
        }
        throw RecordingError.outputMissing
    }

    private func makeResult(url: URL?, duration: TimeInterval) -> RecordingResult? {
        guard let url,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value,
              size > 0 else {
            return nil
        }
        return RecordingResult(url: url, duration: max(0, duration))
    }

    private func cleanup() {
        stream = nil
        recordingOutput = nil
        outputURL = nil
        finishWaiter = nil
        stopping = false
        hasStarted = false
        pendingOutputFailure = nil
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

        let duration = Self.seconds(from: recordingOutput?.recordedDuration ?? .invalid)
        let url = outputURL
        let stream = self.stream
        let waiter = FinishWaiter()
        finishWaiter = waiter

        Task { @MainActor [weak self] in
            guard let self else { return }
            if stopStream, let stream {
                try? await stream.stopCapture()
            }
            var finishSucceeded = false
            do {
                try await waiter.wait(timeout: 20)
                finishSucceeded = true
            } catch {
                finishSucceeded = false
            }
            let result = finishSucceeded && self.pendingOutputFailure == nil
                ? self.makeResult(url: url, duration: duration)
                : nil
            self.cleanup()
            self.onUnexpectedStop?(result, error)
        }
    }

    /// The system can end the recording output without the app calling stop()
    /// (for example from the system recording indicator). The movie is already
    /// finalized in that case; publish it instead of leaving the HUD recording.
    private func handleUnexpectedFinish() {
        guard hasStarted, !stopping else { return }
        stopping = true

        let duration = Self.seconds(from: recordingOutput?.recordedDuration ?? .invalid)
        let url = outputURL
        let stream = self.stream
        NSLog("Swallow recording output finished outside stop(); saving")

        Task { @MainActor [weak self] in
            if let stream {
                try? await stream.stopCapture()
            }
            guard let self else { return }
            let result = self.makeResult(url: url, duration: duration)
            self.cleanup()
            self.onUnexpectedStop?(result, RecordingError.recordingEnded)
        }
    }

    /// Diagnostic-only: remove the recording output without arming the normal
    /// finish waiter, to exercise the unexpected-recording-finish path.
    func stopStreamForDiagnostics() async {
        guard let stream else { return }
        try? await stream.stopCapture()
    }

    /// Diagnostic-only: remove the recording output while the stream is still
    /// running, matching a system-initiated recording stop.
    func removeRecordingOutputForDiagnostics() {
        guard let stream, let recordingOutput else { return }
        try? stream.removeRecordingOutput(recordingOutput)
    }

    private static func seconds(from time: CMTime) -> TimeInterval {
        let seconds = CMTimeGetSeconds(time)
        return seconds.isFinite ? max(0, seconds) : 0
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
