import Foundation

enum ScrollCaptureError: LocalizedError {
    case noDisplay
    case noPermission
    case noScroll
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .noDisplay:
            return "没有找到要截取的屏幕。"
        case .noPermission:
            return "缺少屏幕录制权限。请在系统设置中允许 Swallow 录制屏幕，然后重新启动应用。"
        case .noScroll:
            return "没有检测到滚动内容。请先向下滚动页面，等内容变化后再点完成。"
        case .captureFailed(let message):
            return "滚动截图失败：\(message)"
        }
    }
}
