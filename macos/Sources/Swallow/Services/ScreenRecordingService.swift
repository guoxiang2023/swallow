import AVFoundation
import ScreenCaptureKit

/// Starts and stops a screen recording, including system audio and/or microphone.
@MainActor
protocol ScreenRecordingProviding: AnyObject {
    var isRecording: Bool { get }
    var isPaused: Bool { get }
    var isFinalizing: Bool { get }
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
/// stream. Every output owns exactly one finish handshake. Delegate callbacks
/// are matched by output identity so a stale callback can never resolve a newer
/// segment's waiter. On terminal failure, finalized segments are moved to a
/// recovery folder instead of being deleted.
@available(macOS 15.0, *)
@MainActor
final class ScreenRecordingService: NSObject, ScreenRecordingProviding {

    private enum Phase: Equatable {
        case idle
        case recording
        case pausing
        case paused
        case resuming
        case stopping
        case finalizing
    }

    @MainActor
    private final class OutputSession {
        let output: SCRecordingOutput
        let url: URL
        private let waiter = FinishWaiter()
        private var resolved = false

        init(output: SCRecordingOutput, url: URL) {
            self.output = output
            self.url = url
        }

        func resolve(_ result: Result<Void, Error>) {
            guard !resolved else { return }
            resolved = true
            waiter.resolve(result)
        }

        func wait(timeout: TimeInterval) async throws {
            try await waiter.wait(timeout: timeout)
        }
    }

    private let permission: ScreenPermissionProviding
    private var stream: SCStream?
    private var phase: Phase = .idle
    private var generation = 0
    private var currentSession: OutputSession?
    private var segmentURLs: [URL] = []
    private var segmentDirectory: URL?
    private var nextSegmentIndex = 1
    private var outputURL: URL?
    private var hasStarted = false
    private var streamError: Error?

    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)?

    var isRecording: Bool {
        hasStarted && stream != nil
    }

    var isPaused: Bool {
        phase == .paused
    }

    var isFinalizing: Bool {
        phase == .finalizing
    }

    init(permission: ScreenPermissionProviding = ScreenPermissionService()) {
        self.permission = permission
        super.init()
    }

    func start(_ request: RecordingRequest) async throws {
        // Keep the previous recording's finalization and its segment cleanup
        // completely ahead of a new start. isRecording alone is not enough
        // because it can become false while export/preservation is in flight.
        guard phase == .idle, stream == nil, currentSession == nil, !hasStarted else {
            throw RecordingError.startFailed("上一段录制正在保存，请稍候")
        }
        guard permission.isGranted else { throw RecordingError.noPermission }
        generation += 1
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
        self.currentSession = nil
        self.phase = .idle
        self.hasStarted = false
        self.streamError = nil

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
        phase = .recording
        NSLog("Swallow recording started")
    }

    func pause() async throws {
        guard phase == .recording, let stream, let session = currentSession else {
            throw RecordingError.notRecording
        }
        phase = .pausing
        streamError = nil

        do {
            try stream.removeRecordingOutput(session.output)
            try await session.wait(timeout: 30)
            if let streamError {
                throw streamError
            }
            segmentURLs.append(session.url)
            currentSession = nil
            phase = .paused
            NSLog("Swallow recording paused")
        } catch {
            let terminal = await terminalFailure(error, session: session, stopStream: true)
            throw terminal
        }
    }

    func resume() async throws {
        guard phase == .paused, let stream else {
            throw RecordingError.notRecording
        }
        if let streamError {
            let terminal = await terminalFailure(streamError, session: nil, stopStream: false)
            throw terminal
        }
        do {
            try addOutput(to: stream)
            phase = .recording
            streamError = nil
            NSLog("Swallow recording resumed")
        } catch {
            throw RecordingError.startFailed(error.localizedDescription)
        }
    }

    func stop() async throws -> RecordingResult {
        guard phase == .recording || phase == .paused, let stream else {
            throw RecordingError.notRecording
        }
        let session = currentSession
        phase = .stopping
        streamError = nil
        NSLog("Swallow recording stop requested")

        if let session {
            var stopFailure: Error?
            do {
                try await stream.stopCapture()
            } catch {
                stopFailure = error
            }
            do {
                try await session.wait(timeout: 120)
            } catch {
                let terminal = await terminalFailure(error, session: session, stopStream: false)
                throw terminal
            }
            if let stopFailure {
                NSLog("Swallow stopCapture reported: \(stopFailure.localizedDescription)")
            }
            segmentURLs.append(session.url)
            currentSession = nil
        } else {
            try? await stream.stopCapture()
        }

        do {
            let result = try await mergeSegments()
            cleanupSegments()
            cleanup()
            return result
        } catch {
            let recovery = preserveSegments()
            let temp = segmentDirectory?.path
            cleanup()
            if segmentURLs.isEmpty {
                cleanupSegments()
            }
            throw failureWithRecovery(error, recovery: recovery, temporary: temp)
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
        currentSession = OutputSession(output: output, url: url)
        streamError = nil
    }

    private func mergeSegments() async throws -> RecordingResult {
        guard let outputURL else { throw RecordingError.outputMissing }
        let duration = try await RecordingFileMerger.merge(segmentURLs, to: outputURL)
        return RecordingResult(url: outputURL, duration: duration)
    }

    /// Stops the stream, keeps anything already finalized, and moves segments
    /// to a visible recovery folder. Never deletes recorded parts on failure.
    private func terminalFailure(
        _ error: Error,
        session: OutputSession?,
        stopStream: Bool
    ) async -> Error {
        phase = .finalizing
        let stream = self.stream
        if stopStream, let stream {
            try? await stream.stopCapture()
        }
        if let session {
            try? await session.wait(timeout: 5)
            if fileHasData(session.url), !segmentURLs.contains(session.url) {
                segmentURLs.append(session.url)
            }
        }
        let recovery = preserveSegments()
        let temp = segmentDirectory?.path
        cleanup()
        if segmentURLs.isEmpty {
            cleanupSegments()
        }
        return failureWithRecovery(error, recovery: recovery, temporary: temp)
    }

    private func failureWithRecovery(
        _ error: Error,
        recovery: URL?,
        temporary: String?
    ) -> Error {
        var detail = error.localizedDescription
        if let recovery {
            detail += "。已保留录制分片：\(recovery.path)"
        } else if let temporary {
            detail += "。录制分片保存在：\(temporary)"
        }
        return RecordingError.stopFailed(detail)
    }

    private func preserveSegments() -> URL? {
        let result = RecordingRecovery.preserve(
            segmentURLs,
            near: outputURL,
            fallbackDirectory: segmentDirectory
        )
        segmentURLs = result.remaining
        return result.folder
    }

    private func fileHasData(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value else {
            return false
        }
        return size > 0
    }

    private func cleanup() {
        stream = nil
        currentSession = nil
        outputURL = nil
        hasStarted = false
        phase = .idle
        streamError = nil
    }

    private func cleanupSegments() {
        segmentURLs = []
        if let segmentDirectory {
            try? FileManager.default.removeItem(at: segmentDirectory)
        }
        segmentDirectory = nil
        nextSegmentIndex = 1
    }

    private func session(for output: SCRecordingOutput) -> OutputSession? {
        guard let currentSession, currentSession.output === output else { return nil }
        return currentSession
    }

    private func handleUnexpectedStop(_ error: Error, stopStream: Bool) {
        guard phase == .recording || phase == .paused else { return }
        phase = .finalizing
        let stream = self.stream
        let session = currentSession
        let generation = self.generation

        Task { @MainActor [weak self] in
            guard let self else { return }
            if stopStream, let stream {
                try? await stream.stopCapture()
            }
            if let session {
                try? await session.wait(timeout: 5)
                if self.fileHasData(session.url), !self.segmentURLs.contains(session.url) {
                    self.segmentURLs.append(session.url)
                }
            }
            guard generation == self.generation else { return }
            do {
                let result = try await self.mergeSegments()
                self.cleanupSegments()
                self.cleanup()
                self.onUnexpectedStop?(result, error)
            } catch {
                let recovery = self.preserveSegments()
                let temp = self.segmentDirectory?.path
                self.cleanup()
                if self.segmentURLs.isEmpty {
                    self.cleanupSegments()
                }
                self.onUnexpectedStop?(
                    nil,
                    self.failureWithRecovery(error, recovery: recovery, temporary: temp)
                )
            }
        }
    }

    /// The system can end the recording output without the app calling stop()
    /// (for example from the system recording indicator). The movie is already
    /// finalized in that case; publish it instead of leaving the HUD recording.
    private func handleUnexpectedFinish() {
        guard phase == .recording, let session = currentSession else { return }
        phase = .finalizing
        let stream = self.stream
        let generation = self.generation
        segmentURLs.append(session.url)
        currentSession = nil
        NSLog("Swallow recording output finished outside stop(); saving")

        Task { @MainActor [weak self] in
            guard let self else { return }
            if let stream {
                try? await stream.stopCapture()
            }
            guard generation == self.generation else { return }
            do {
                let result = try await self.mergeSegments()
                self.cleanupSegments()
                self.cleanup()
                self.onUnexpectedStop?(result, RecordingError.recordingEnded)
            } catch {
                let recovery = self.preserveSegments()
                let temp = self.segmentDirectory?.path
                self.cleanup()
                if self.segmentURLs.isEmpty {
                    self.cleanupSegments()
                }
                self.onUnexpectedStop?(
                    nil,
                    self.failureWithRecovery(error, recovery: recovery, temporary: temp)
                )
            }
        }
    }

    /// Diagnostic-only: remove the recording output without arming a pause or
    /// stop waiter, to exercise the unexpected-recording-finish path.
    func stopStreamForDiagnostics() async {
        guard let stream else { return }
        try? await stream.stopCapture()
    }

    /// Diagnostic-only: remove the output while the stream is still running,
    /// matching a system-initiated recording stop.
    func removeRecordingOutputForDiagnostics() {
        guard let stream, let session = currentSession else { return }
        try? stream.removeRecordingOutput(session.output)
    }
}

// MARK: - ScreenCaptureKit delegates

@available(macOS 15.0, *)
extension ScreenRecordingService: SCStreamDelegate {

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            // A late callback from a previous stream must never touch the
            // current capture or its finalization state.
            guard let self, self.hasStarted, self.stream === stream else { return }
            switch self.phase {
            case .recording, .paused:
                self.handleUnexpectedStop(error, stopStream: false)
            case .pausing, .stopping:
                self.streamError = error
                // Unblock the operation instead of making it wait for a full
                // timeout. The operation owns the terminal handling.
                self.currentSession?.resolve(.failure(error))
            case .idle, .resuming, .finalizing:
                break
            }
        }
    }
}

@available(macOS 15.0, *)
extension ScreenRecordingService: SCRecordingOutputDelegate {

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {}

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, let session = self.session(for: recordingOutput) else { return }
            session.resolve(.failure(error))
            switch self.phase {
            case .recording:
                self.handleUnexpectedStop(error, stopStream: true)
            case .pausing, .stopping:
                self.streamError = error
            case .paused:
                self.handleUnexpectedStop(error, stopStream: false)
            case .idle, .resuming, .finalizing:
                break
            }
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in
            guard let self, let session = self.session(for: recordingOutput) else { return }
            NSLog("Swallow recording output finished")
            session.resolve(.success(()))
            if self.phase == .recording {
                self.handleUnexpectedFinish()
            }
        }
    }
}

// MARK: - Finish handshake

/// Bridges one non-async SCRecordingOutput delegate callback into one output's
/// synchronous pause/stop wait. Each output gets its own instance.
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
