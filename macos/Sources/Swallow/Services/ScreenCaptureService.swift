import AppKit
import ScreenCaptureKit

/// Produces frozen screen images for the requested displays.
protocol ScreenCapturing {
    func capture(displayIDs: [CGDirectDisplayID]) async throws -> [CGDirectDisplayID: CGImage]
}

enum ScreenCaptureError: LocalizedError {
    case noPermission
    case noDisplays

    var errorDescription: String? {
        switch self {
        case .noPermission:
            return "缺少屏幕录制权限。请在系统设置中允许 Swallow 录制屏幕，然后重新启动应用。"
        case .noDisplays:
            return "没有截取到任何屏幕画面。"
        }
    }
}

struct ScreenCaptureService: ScreenCapturing {
    private let permission: ScreenPermissionProviding

    init(permission: ScreenPermissionProviding = ScreenPermissionService()) {
        self.permission = permission
    }

    func capture(displayIDs: [CGDirectDisplayID]) async throws -> [CGDirectDisplayID: CGImage] {
        guard permission.isGranted else { throw ScreenCaptureError.noPermission }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        var images: [CGDirectDisplayID: CGImage] = [:]

        for id in displayIDs {
            guard let display = content.displays.first(where: { $0.displayID == id }) else { continue }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            // SCDisplay.width/height are in points; the stream configuration is in pixels.
            // Without the point-to-pixel scale the screenshot is rendered at 1x and
            // upscaled on Retina displays, which looks blurry in the overlay and output.
            let pointPixelScale = CGFloat(filter.pointPixelScale)
            let configuration = SCStreamConfiguration()
            configuration.width = max(1, Int((CGFloat(display.width) * pointPixelScale).rounded()))
            configuration.height = max(1, Int((CGFloat(display.height) * pointPixelScale).rounded()))
            configuration.captureResolution = .best
            configuration.scalesToFit = false
            configuration.preservesAspectRatio = true
            configuration.showsCursor = false
            configuration.capturesAudio = false
            do {
                let image = try await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: configuration
                )
                images[id] = image
            } catch {
                // Extremely rare fallback for displays ScreenCaptureKit refuses.
                if let fallback = CGDisplayCreateImage(id) {
                    images[id] = fallback
                }
            }
        }

        guard !images.isEmpty else { throw ScreenCaptureError.noDisplays }
        return images
    }
}
