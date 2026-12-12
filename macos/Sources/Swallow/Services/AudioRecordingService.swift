import AVFoundation
import Foundation

@MainActor
protocol AudioRecordingProviding: AnyObject {
    var isRecording: Bool { get }
    var isPaused: Bool { get }
    var onLevel: ((Float) -> Void)? { get set }
    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)? { get set }
    func start(_ request: AudioRecordingRequest) async throws
    func pause() async throws
    func resume() async throws
    func stop() async throws -> RecordingResult
}

/// Microphone-only recording. The HUD polls the input level while the recorder
/// writes AAC audio directly to an .m4a file.
@MainActor
final class AudioRecordingService: NSObject, AudioRecordingProviding {
    private var recorder: AVAudioRecorder?
    private var levelTimer: Timer?
    private var active = false
    private var paused = false
    private var outputURL: URL?

    var onLevel: ((Float) -> Void)?
    var onUnexpectedStop: ((RecordingResult?, Error) -> Void)?

    var isRecording: Bool { active }
    var isPaused: Bool { paused }

    func start(_ request: AudioRecordingRequest) async throws {
        guard !active else { throw RecordingError.alreadyRecording }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        let recorder: AVAudioRecorder
        do {
            recorder = try AVAudioRecorder(url: request.outputURL, settings: settings)
        } catch {
            throw RecordingError.startFailed(error.localizedDescription)
        }
        recorder.isMeteringEnabled = true
        recorder.delegate = self
        guard recorder.prepareToRecord(), recorder.record() else {
            try? FileManager.default.removeItem(at: request.outputURL)
            throw RecordingError.startFailed("无法启动麦克风录音")
        }

        self.recorder = recorder
        outputURL = request.outputURL
        active = true
        paused = false
        startLevelTimer()
        NSLog("Swallow audio recording started")
    }

    func pause() async throws {
        guard active, !paused, let recorder else { throw RecordingError.notRecording }
        recorder.pause()
        paused = true
        levelTimer?.invalidate()
        levelTimer = nil
        onLevel?(0)
    }

    func resume() async throws {
        guard active, paused, let recorder else { throw RecordingError.notRecording }
        guard recorder.record() else {
            throw RecordingError.startFailed("无法继续录音")
        }
        paused = false
        startLevelTimer()
    }

    func stop() async throws -> RecordingResult {
        guard active, let recorder, let outputURL else { throw RecordingError.notRecording }
        let duration = recorder.currentTime
        active = false
        paused = false
        levelTimer?.invalidate()
        levelTimer = nil
        recorder.stop()
        self.recorder = nil

        let attributes = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0 else { throw RecordingError.outputMissing }
        self.outputURL = nil
        return RecordingResult(url: outputURL, duration: max(0, duration))
    }

    /// One identity-checked teardown for both unexpected finish and encode
    /// errors. Whichever callback arrives first wins; the other is ignored.
    private func handleUnexpectedRecorderEnd(
        _ recorder: AVAudioRecorder,
        success: Bool,
        error: Error?
    ) {
        guard self.recorder === recorder, active else { return }

        let url = outputURL
        let duration = recorder.currentTime

        active = false
        paused = false
        levelTimer?.invalidate()
        levelTimer = nil
        self.recorder = nil
        outputURL = nil
        recorder.stop()
        onLevel?(0)

        let hasData: Bool = {
            guard let url,
                  let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = (attributes[.size] as? NSNumber)?.int64Value else {
                return false
            }
            return size > 0
        }()

        if success, let url, hasData {
            onUnexpectedStop?(
                RecordingResult(url: url, duration: max(0, duration)),
                RecordingError.recordingEnded
            )
            return
        }

        var detail = error?.localizedDescription ?? "录音被系统提前结束"
        if let url, hasData {
            detail += "。文件可能仍在：\(url.path)"
        }
        onUnexpectedStop?(nil, RecordingError.stopFailed(detail))
    }

    private func startLevelTimer() {
        levelTimer?.invalidate()
        let timer = Timer(timeInterval: 0.05, target: self, selector: #selector(tickLevel), userInfo: nil, repeats: true)
        levelTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func tickLevel() {
        guard let recorder, !paused else { return }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)
        let normalized = Float(max(0, min(1, (power + 55) / 55)))
        onLevel?(normalized)
    }
}

extension AudioRecordingService: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.handleUnexpectedRecorderEnd(recorder, success: flag, error: nil)
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor [weak self] in
            self?.handleUnexpectedRecorderEnd(recorder, success: false, error: error)
        }
    }
}
