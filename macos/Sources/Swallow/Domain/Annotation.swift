import CoreGraphics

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
