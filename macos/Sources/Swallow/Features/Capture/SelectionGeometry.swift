import CoreGraphics

struct ResizeEdge: OptionSet {
    let rawValue: Int

    static let left = ResizeEdge(rawValue: 1 << 0)
    static let right = ResizeEdge(rawValue: 1 << 1)
    static let top = ResizeEdge(rawValue: 1 << 2)
    static let bottom = ResizeEdge(rawValue: 1 << 3)
}

/// Pure point-space geometry for selection hit testing and drag operations.
enum SelectionGeometry {
    static func edges(at point: CGPoint, in rect: CGRect, tolerance: CGFloat = 6) -> ResizeEdge? {
        guard point.x >= rect.minX - tolerance,
              point.x <= rect.maxX + tolerance,
              point.y >= rect.minY - tolerance,
              point.y <= rect.maxY + tolerance else {
            return nil
        }

        var edges: ResizeEdge = []
        if abs(point.x - rect.minX) <= tolerance { edges.insert(.left) }
        if abs(point.x - rect.maxX) <= tolerance { edges.insert(.right) }
        if abs(point.y - rect.minY) <= tolerance { edges.insert(.top) }
        if abs(point.y - rect.maxY) <= tolerance { edges.insert(.bottom) }
        return edges.isEmpty ? nil : edges
    }

    static func moved(_ rect: CGRect, by delta: CGVector, within bounds: CGRect) -> CGRect {
        var origin = CGPoint(x: rect.minX + delta.dx, y: rect.minY + delta.dy)
        origin.x = min(max(0, origin.x), max(0, bounds.width - rect.width))
        origin.y = min(max(0, origin.y), max(0, bounds.height - rect.height))
        return CGRect(origin: origin, size: rect.size)
    }

    static func resized(
        _ rect: CGRect,
        by delta: CGVector,
        edges: ResizeEdge,
        within bounds: CGRect,
        minimum: CGFloat = 20
    ) -> CGRect {
        var minX = rect.minX
        var maxX = rect.maxX
        var minY = rect.minY
        var maxY = rect.maxY

        if edges.contains(.left) {
            minX = max(0, min(rect.minX + delta.dx, maxX - minimum))
        }
        if edges.contains(.right) {
            maxX = min(bounds.width, max(rect.maxX + delta.dx, minX + minimum))
        }
        if edges.contains(.top) {
            minY = max(0, min(rect.minY + delta.dy, maxY - minimum))
        }
        if edges.contains(.bottom) {
            maxY = min(bounds.height, max(rect.maxY + delta.dy, minY + minimum))
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
