import AppKit
import AVFoundation

enum MicrophonePermissionStatus {
    case notDetermined
    case denied
    case restricted
    case authorized
}

protocol MicrophonePermissionProviding {
    var status: MicrophonePermissionStatus { get }
    func request() async -> Bool
    @MainActor func openSettings()
}

struct MicrophonePermissionService: MicrophonePermissionProviding {
    var status: MicrophonePermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .restricted: return .restricted
        case .authorized: return .authorized
        @unknown default: return .denied
        }
    }

    func request() async -> Bool {
        switch status {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    @MainActor
    func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
