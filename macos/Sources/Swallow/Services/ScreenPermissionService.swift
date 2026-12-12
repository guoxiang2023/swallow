import AppKit

/// Reads and requests the macOS screen-recording permission.
protocol ScreenPermissionProviding {
    var isGranted: Bool { get }
    @discardableResult func request() -> Bool
    @MainActor func openSettings()
}

struct ScreenPermissionService: ScreenPermissionProviding {
    var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    func request() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    @MainActor
    func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }
}
