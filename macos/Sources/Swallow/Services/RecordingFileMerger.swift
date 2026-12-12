import AVFoundation
import Foundation

/// Concatenates the MP4 segments produced across pause/resume into one movie.
enum RecordingFileMerger {
    static func merge(_ segments: [URL], to outputURL: URL) async throws -> TimeInterval {
        guard !segments.isEmpty else { throw RecordingError.outputMissing }
        try? FileManager.default.removeItem(at: outputURL)

        if segments.count == 1 {
            try FileManager.default.moveItem(at: segments[0], to: outputURL)
            return try await duration(of: outputURL)
        }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw RecordingError.stopFailed("无法创建视频合成轨道")
        }
        var audioTrack: AVMutableCompositionTrack?
        var cursor = CMTime.zero

        for url in segments {
            let asset = AVURLAsset(url: url)
            let assetDuration = try await asset.load(.duration)
            guard assetDuration.isValid, CMTimeGetSeconds(assetDuration) > 0 else { continue }
            guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
                continue
            }
            try videoTrack.insertTimeRange(
                CMTimeRange(start: .zero, duration: assetDuration),
                of: sourceVideo,
                at: cursor
            )
            if let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first {
                if audioTrack == nil {
                    audioTrack = composition.addMutableTrack(
                        withMediaType: .audio,
                        preferredTrackID: kCMPersistentTrackID_Invalid
                    )
                }
                try audioTrack?.insertTimeRange(
                    CMTimeRange(start: .zero, duration: assetDuration),
                    of: sourceAudio,
                    at: cursor
                )
            }
            cursor = CMTimeAdd(cursor, assetDuration)
        }

        guard CMTimeGetSeconds(cursor) > 0 else { throw RecordingError.outputMissing }
        guard let exporter = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw RecordingError.stopFailed("无法创建视频导出会话")
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { continuation in
            exporter.exportAsynchronously {
                continuation.resume()
            }
        }
        guard exporter.status == .completed else {
            throw RecordingError.stopFailed(
                exporter.error?.localizedDescription ?? "拼接暂停前后的录制失败"
            )
        }
        return max(0, CMTimeGetSeconds(cursor))
    }

    private static func duration(of url: URL) async throws -> TimeInterval {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let seconds = CMTimeGetSeconds(duration)
        return seconds.isFinite ? max(0, seconds) : 0
    }
}
