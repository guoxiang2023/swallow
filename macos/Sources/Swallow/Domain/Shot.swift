import AppKit

final class Shot {
    let image: CGImage
    let pointSize: CGSize
    let pngData: Data?
    let nsImage: NSImage

    init(image: CGImage, pointSize: CGSize) {
        self.image = image
        self.pointSize = pointSize

        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = pointSize
        self.pngData = rep.representation(using: .png, properties: [:])

        let nsImage = NSImage(size: pointSize)
        nsImage.addRepresentation(rep)
        self.nsImage = nsImage
    }
}
