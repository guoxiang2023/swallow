import CoreGraphics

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

enum Annotation {
    case rect(CGRect)
    case ellipse(CGRect)
    case arrow(from: CGPoint, to: CGPoint)
    case pen(points: [CGPoint])
    case mosaic(CGRect)
    case text(String, CGPoint)

    func translated(by delta: CGPoint) -> Annotation {
        guard delta != .zero else { return self }
        switch self {
        case .rect(let r):
            return .rect(r.offsetBy(dx: delta.x, dy: delta.y))
        case .ellipse(let r):
            return .ellipse(r.offsetBy(dx: delta.x, dy: delta.y))
        case .arrow(let from, let to):
            return .arrow(
                from: CGPoint(x: from.x + delta.x, y: from.y + delta.y),
                to: CGPoint(x: to.x + delta.x, y: to.y + delta.y)
            )
        case .pen(let points):
            return .pen(points: points.map { CGPoint(x: $0.x + delta.x, y: $0.y + delta.y) })
        case .mosaic(let r):
            return .mosaic(r.offsetBy(dx: delta.x, dy: delta.y))
        case .text(let string, let point):
            return .text(string, CGPoint(x: point.x + delta.x, y: point.y + delta.y))
        }
    }
}
