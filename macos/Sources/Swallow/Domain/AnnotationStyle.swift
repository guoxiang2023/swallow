import AppKit
import CoreGraphics

/// Shared annotation palette and typography.
enum AnnotationStyle {
    static let color = NSColor(srgbRed: 1.0, green: 0.23, blue: 0.18, alpha: 1.0)
    static let strokeColor = CGColor(srgbRed: 1.0, green: 0.23, blue: 0.18, alpha: 1.0)
    static let lineWidth: CGFloat = 2.0
    static let textFontSize: CGFloat = 16.0
    static let textTopPadding: CGFloat = 3.0
    static let mosaicBlockSize: CGFloat = 10.0
}
