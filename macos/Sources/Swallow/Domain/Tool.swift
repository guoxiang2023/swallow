import Foundation

/// User-selectable annotation tools. Adding a case also drives the toolbar order.
enum Tool: Int, CaseIterable {
    case rect
    case ellipse
    case arrow
    case pen
    case mosaic
    case text

    var title: String {
        switch self {
        case .rect: return "矩形"
        case .ellipse: return "椭圆"
        case .arrow: return "箭头"
        case .pen: return "画笔"
        case .mosaic: return "马赛克"
        case .text: return "文字"
        }
    }

    var shortcut: String {
        switch self {
        case .rect: return "R"
        case .ellipse: return "O"
        case .arrow: return "A"
        case .pen: return "P"
        case .mosaic: return "M"
        case .text: return "T"
        }
    }

    var symbolName: String {
        switch self {
        case .rect: return "rectangle"
        case .ellipse: return "circle"
        case .arrow: return "arrow.up.right"
        case .pen: return "pencil"
        case .mosaic: return "square.grid.3x3"
        case .text: return "text.cursor"
        }
    }

    var tooltip: String {
        self == .text ? "输入文字 (T)" : "\(title) (\(shortcut))"
    }
}
