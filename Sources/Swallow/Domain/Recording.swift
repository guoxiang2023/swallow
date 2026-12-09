import CoreGraphics
import Foundation

/// Which audio sources a screen recording should include.
struct RecordingAudioOptions: Equatable {
    var systemAudio: Bool
    var microphone: Bool

    static let `default` = RecordingAudioOptions(systemAudio: true, microphone: true)

    var isSilent: Bool {
        !systemAudio && !microphone
    }
}

/// A request to record a rectangular part of one display.
struct RecordingRequest {
    let displayID: CGDirectDisplayID
    /// Display-local points, top-left origin, matching the frozen overlay.
    let sourceRect: CGRect
    let outputURL: URL
    let audio: RecordingAudioOptions
}

/// A finished recording on disk.
struct RecordingResult {
    let url: URL
    let duration: TimeInterval
}

enum RecordingError: LocalizedError {
    case unsupportedOS
    case noPermission
    case displayUnavailable
    case invalidSelection
    case alreadyRecording
    case notRecording
    case startFailed(String)
    case stopFailed(String)
    case finishTimeout
    case outputMissing
    case recordingEnded

    var errorDescription: String? {
        switch self {
        case .unsupportedOS:
            return "屏幕录制需要 macOS 15 或更高版本。截图功能不受影响。"
        case .noPermission:
            return "缺少屏幕与系统音频录制权限。请在系统设置中允许 Swallow，然后重新启动应用。"
        case .displayUnavailable:
            return "找不到要录制的屏幕，请重新选择录制区域。"
        case .invalidSelection:
            return "录制区域太小或超出屏幕，请重新框选。"
        case .alreadyRecording:
            return "已经在录制中。"
        case .notRecording:
            return "当前没有正在进行的录制。"
        case .startFailed(let detail):
            return "无法开始录制：\(detail)"
        case .stopFailed(let detail):
            return "停止录制时出错：\(detail)"
        case .finishTimeout:
            return "等待录制文件保存超时。文件可能仍在写入，请稍后查看录制文件夹。"
        case .outputMissing:
            return "录制文件没有生成或内容为空。"
        case .recordingEnded:
            return "录制已由系统结束。"
        }
    }
}

/// A microphone-only recording request.
struct AudioRecordingRequest {
    let outputURL: URL
}
