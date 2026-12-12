import Foundation

struct RecordingRecoveryResult {
    let folder: URL?
    let remaining: [URL]
    let savedCount: Int
}

/// Moves finalized segment files into a visible recovery folder beside the
/// intended movie. A terminal recorder failure must never delete the parts
/// that were already written.
enum RecordingRecovery {
    static func preserve(
        _ segments: [URL],
        near outputURL: URL?,
        fallbackDirectory: URL?
    ) -> RecordingRecoveryResult {
        let existing = segments.filter(fileHasData)
        guard !existing.isEmpty else {
            return RecordingRecoveryResult(folder: nil, remaining: [], savedCount: 0)
        }
        guard let base = outputURL?.deletingLastPathComponent()
                ?? fallbackDirectory?.deletingLastPathComponent() else {
            return RecordingRecoveryResult(folder: nil, remaining: existing, savedCount: 0)
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let suffix = String(UUID().uuidString.prefix(4))
        let folder = base.appendingPathComponent(
            "Swallow-recovered-\(formatter.string(from: Date()))-\(suffix)",
            isDirectory: true
        )
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return RecordingRecoveryResult(folder: nil, remaining: existing, savedCount: 0)
        }

        var remaining: [URL] = []
        var saved = 0
        for (index, url) in existing.enumerated() {
            let destination = folder.appendingPathComponent("part-\(index + 1).mp4")
            do {
                try FileManager.default.moveItem(at: url, to: destination)
                saved += 1
            } catch {
                do {
                    try FileManager.default.copyItem(at: url, to: destination)
                    saved += 1
                } catch {
                    remaining.append(url)
                }
            }
        }

        if saved == 0 {
            try? FileManager.default.removeItem(at: folder)
            return RecordingRecoveryResult(folder: nil, remaining: remaining, savedCount: 0)
        }
        return RecordingRecoveryResult(folder: folder, remaining: remaining, savedCount: saved)
    }

    private static func fileHasData(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value else {
            return false
        }
        return size > 0
    }
}
