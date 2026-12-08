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

enum ImageOutput {
    static func folderURL() -> URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return pictures.appendingPathComponent("Swallow", isDirectory: true)
    }

    @MainActor
    static func copyToPasteboard(_ shot: Shot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let png = shot.pngData {
            pasteboard.setData(png, forType: .png)
        }
        if let tiff = shot.nsImage.tiffRepresentation {
            pasteboard.setData(tiff, forType: .tiff)
        }
    }

    @MainActor
    @discardableResult
    static func save(_ shot: Shot) -> URL? {
        guard let data = shot.pngData else { return nil }
        let directory = folderURL()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return nil
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let stamp = formatter.string(from: Date())
        var url = directory.appendingPathComponent("Swallow_\(stamp).png")
        var index = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("Swallow_\(stamp)_\(index).png")
            index += 1
        }
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    @MainActor
    static func openFolder() {
        let url = folderURL()
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
