import CoreGraphics
import Vision

/// Recognizes text in a selection image on a background queue.
protocol TextRecognizing {
    func recognize(in image: CGImage, completion: @escaping @MainActor (String?) -> Void)
}

struct OCRService: TextRecognizing {
    nonisolated init() {}

    /// Recognizes text on a background queue; completion is delivered on the main actor.
    func recognize(in image: CGImage, completion: @escaping @MainActor (String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
                let observations = (request.results ?? []).sorted {
                    $0.boundingBox.midY > $1.boundingBox.midY
                }
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                Task { @MainActor in completion(text.isEmpty ? nil : text) }
            } catch {
                Task { @MainActor in completion(nil) }
            }
        }
    }
}
