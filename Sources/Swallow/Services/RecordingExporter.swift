import AppKit

/// Owns the video output folder and produces collision-free file URLs.
@MainActor
protocol RecordingExporting {
    func folderURL() -> URL
    func makeOutputURL() -> URL
    func openFolder()
}

struct RecordingExporter: RecordingExporting {
    nonisolated init() {}

    func folderURL() -> URL {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        return movies.appendingPathComponent("Swallow", isDirectory: true)
    }

    func makeOutputURL() -> URL {
        let directory = folderURL()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let stamp = formatter.string(from: Date())

        var url = directory.appendingPathComponent("Swallow_\(stamp).mp4")
        var index = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("Swallow_\(stamp)_\(index).mp4")
            index += 1
        }
        return url
    }

    func openFolder() {
        let url = folderURL()
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
