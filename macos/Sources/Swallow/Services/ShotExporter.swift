import AppKit

/// Copies or persists a completed screenshot.
@MainActor
protocol ShotExporting {
    func copyToPasteboard(_ shot: Shot)
    @discardableResult func save(_ shot: Shot) -> URL?
    func folderURL() -> URL
    func openFolder()
}

struct ShotExporter: ShotExporting {
    nonisolated init() {}

    func folderURL() -> URL {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return pictures.appendingPathComponent("Swallow", isDirectory: true)
    }

    func copyToPasteboard(_ shot: Shot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let png = shot.pngData {
            pasteboard.setData(png, forType: .png)
        }
        if let tiff = shot.nsImage.tiffRepresentation {
            pasteboard.setData(tiff, forType: .tiff)
        }
    }

    @discardableResult
    func save(_ shot: Shot) -> URL? {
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

    func openFolder() {
        let url = folderURL()
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
