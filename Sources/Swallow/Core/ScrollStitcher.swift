import CoreGraphics
import Foundation

/// Builds a vertically-scrolled screenshot by finding the overlap between
/// successive frames. Pixels are kept top-left oriented in RGBA buffers so
/// appending strips is exact (no repeated CGImage draw/round trips).
final class ScrollStitcher {
    enum AppendResult: Equatable {
        case appended(pixels: Int)
        case duplicate
        case noOverlap
        case limitReached
    }

    private struct Strip {
        let data: Data
        let height: Int
    }

    let pixelWidth: Int
    let framePixelHeight: Int
    private(set) var totalPixelHeight: Int
    private(set) var appendedFrames = 1
    private(set) var hadGap = false

    private let maxTotalHeight: Int
    private let basePixels: [UInt8]
    private var strips: [Strip] = []
    private var prevPixels: [UInt8]

    private let grayWidth: Int
    private let grayHeight: Int
    private let grayStepX: Int
    private let grayStepY: Int
    private var prevGray: [UInt8]

    init?(frame: CGImage) {
        let width = frame.width
        let height = frame.height
        guard width > 0, height > 0 else { return nil }
        pixelWidth = width
        framePixelHeight = height
        totalPixelHeight = height
        maxTotalHeight = min(30000, max(4000, 60_000_000 / max(width, 1)))

        basePixels = Self.rgbaPixels(of: frame, width: width, height: height)
        prevPixels = basePixels

        let sx = max(1, (width + 255) / 256)
        grayStepX = sx
        grayWidth = (width + sx - 1) / sx
        let sy = max(1, (height + 249) / 250)
        grayStepY = sy
        grayHeight = (height + sy - 1) / sy
        prevGray = Self.downsample(
            prevPixels,
            width: width,
            height: height,
            grayWidth: grayWidth,
            grayHeight: grayHeight,
            stepX: grayStepX,
            stepY: grayStepY
        )
    }

    func addFrame(_ frame: CGImage) -> AppendResult {
        let newPixels = Self.rgbaPixels(of: frame, width: pixelWidth, height: framePixelHeight)
        let newGray = Self.downsample(
            newPixels,
            width: pixelWidth,
            height: framePixelHeight,
            grayWidth: grayWidth,
            grayHeight: grayHeight,
            stepX: grayStepX,
            stepY: grayStepY
        )

        // Identical frames (user paused) are common; reject them before searching.
        if Self.meanAbsDiff(prevGray, newGray) < 0.8 {
            return .duplicate
        }

        guard let shift = findShift(newPixels: newPixels, newGray: newGray) else {
            hadGap = true
            return .noOverlap
        }
        guard shift >= 2 else { return .duplicate }
        guard totalPixelHeight + shift <= maxTotalHeight else {
            return .limitReached
        }

        let start = (framePixelHeight - shift) * pixelWidth * 4
        let end = framePixelHeight * pixelWidth * 4
        let stripData = Data(newPixels[start..<end])
        strips.append(Strip(data: stripData, height: shift))
        totalPixelHeight += shift
        appendedFrames += 1
        prevPixels = newPixels
        prevGray = newGray
        return .appended(pixels: shift)
    }

    /// Composites the first frame plus every new bottom strip. Returns an RGBA
    /// image whose height is `totalPixelHeight`.
    func makeImage() -> CGImage? {
        guard totalPixelHeight > 0 else { return nil }
        var output = Data(count: pixelWidth * totalPixelHeight * 4)
        output.withUnsafeMutableBytes { dst in
            guard let d = dst.baseAddress else { return }
            basePixels.withUnsafeBytes { src in
                if let s = src.baseAddress {
                    memcpy(d, s, min(dst.count, src.count))
                }
            }
            var offset = framePixelHeight * pixelWidth * 4
            for strip in strips {
                let count = strip.height * pixelWidth * 4
                guard offset + count <= dst.count else { break }
                strip.data.withUnsafeBytes { src in
                    if let s = src.baseAddress {
                        memcpy(d.advanced(by: offset), s, count)
                    }
                }
                offset += count
            }
        }
        // Bridge without making another full-image copy; the provider retains
        // the CFData for the lifetime of the image.
        guard let provider = CGDataProvider(data: output as CFData) else { return nil }
        return CGImage(
            width: pixelWidth,
            height: totalPixelHeight,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: pixelWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    // MARK: - Shift detection

    private func findShift(newPixels: [UInt8], newGray: [UInt8]) -> Int? {
        let bandHeight = max(6, grayHeight / 6)
        guard grayHeight > bandHeight * 2 else { return nil }

        // Try several textured bands. The top can hold a sticky header, so
        // include lower bands too; the lowest matching score wins. Bands that
        // are too low cannot match after a large scroll and simply fail.
        let candidateTops = [12, 20, 28, 36].map { grayHeight * $0 / 100 }
        var best: (shift: Int, score: Double, top: Int)?
        let xStep = 2

        for candidateTop in candidateTops {
            let bandTop = min(max(0, candidateTop), grayHeight - bandHeight)
            let variance = Self.variance(prevGray, width: grayWidth, top: bandTop, height: bandHeight)
            guard variance > 2 else { continue }
            let maxShift = grayHeight - bandTop - bandHeight - 1
            guard maxShift >= 2 else { continue }

            var scores = [Double](repeating: .greatestFiniteMagnitude, count: maxShift + 1)
            var bandBestShift = 0
            var bandBestScore = Double.greatestFiniteMagnitude

            for shift in 1...maxShift {
                var sum = 0
                var count = 0
                for row in 0..<bandHeight {
                    let prevRow = bandTop + shift + row
                    let newRow = bandTop + row
                    var x = 0
                    while x < grayWidth {
                        let d = Int(prevGray[prevRow * grayWidth + x]) - Int(newGray[newRow * grayWidth + x])
                        sum += abs(d)
                        count += 1
                        x += xStep
                    }
                }
                let score = Double(sum) / Double(max(count, 1))
                scores[shift] = score
                if score < bandBestScore {
                    bandBestScore = score
                    bandBestShift = shift
                }
            }

            guard bandBestScore <= 18 else { continue }
            var secondScore = Double.greatestFiniteMagnitude
            for shift in 1...maxShift where abs(shift - bandBestShift) > 3 {
                secondScore = min(secondScore, scores[shift])
            }
            if bandBestScore > 3 && secondScore < bandBestScore + 0.8 { continue }
            if best == nil || bandBestScore < best!.score {
                best = (bandBestShift, bandBestScore, bandTop)
            }
        }

        guard let best else { return nil }

        // Refine at native resolution around the coarse estimate.
        let coarseFull = best.shift * grayStepY
        let bandTopFull = best.top * grayStepY
        let bandHeightFull = min(80, max(16, framePixelHeight / 8))
        guard bandTopFull + bandHeightFull < framePixelHeight else { return nil }
        let maxFull = framePixelHeight - bandTopFull - bandHeightFull - 1
        let lower = max(1, coarseFull - 12)
        let upper = min(maxFull, coarseFull + 12)
        guard lower <= upper else { return nil }

        var refined = coarseFull
        var refinedScore = Double.greatestFiniteMagnitude
        let fullXStep = max(1, pixelWidth / 500)

        for shift in lower...upper {
            var sum = 0
            var count = 0
            var y = 0
            while y < bandHeightFull {
                let prevRow = bandTopFull + shift + y
                let newRow = bandTopFull + y
                var x = 0
                while x < pixelWidth {
                    let pi = (prevRow * pixelWidth + x) * 4
                    let ni = (newRow * pixelWidth + x) * 4
                    let p = (Int(prevPixels[pi]) * 77 + Int(prevPixels[pi + 1]) * 150 + Int(prevPixels[pi + 2]) * 29) >> 8
                    let n = (Int(newPixels[ni]) * 77 + Int(newPixels[ni + 1]) * 150 + Int(newPixels[ni + 2]) * 29) >> 8
                    sum += abs(p - n)
                    count += 1
                    x += fullXStep
                }
                y += 1
            }
            let score = Double(sum) / Double(max(count, 1))
            let distance = abs(shift - coarseFull)
            let bestDistance = abs(refined - coarseFull)
            if score < refinedScore - 0.001 || (abs(score - refinedScore) <= 0.001 && distance < bestDistance) {
                refinedScore = score
                refined = shift
            }
        }

        guard refinedScore <= 14 else { return nil }
        return refined
    }

    // MARK: - Pixel helpers

    private static func rgbaPixels(of image: CGImage, width: Int, height: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.interpolationQuality = .none
            // CGImage rows are top-down; a CGBitmapContext without a flip
            // stores them in that same order, so row 0 is the screenshot top.
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return pixels
    }

    private static func downsample(
        _ pixels: [UInt8],
        width: Int,
        height: Int,
        grayWidth: Int,
        grayHeight: Int,
        stepX: Int,
        stepY: Int
    ) -> [UInt8] {
        var output = [UInt8](repeating: 0, count: grayWidth * grayHeight)
        for y in 0..<grayHeight {
            let py = min(height - 1, y * stepY)
            for x in 0..<grayWidth {
                let px = min(width - 1, x * stepX)
                let i = (py * width + px) * 4
                let value = (Int(pixels[i]) * 77 + Int(pixels[i + 1]) * 150 + Int(pixels[i + 2]) * 29) >> 8
                output[y * grayWidth + x] = UInt8(value)
            }
        }
        return output
    }

    private static func meanAbsDiff(_ a: [UInt8], _ b: [UInt8]) -> Double {
        let count = min(a.count, b.count)
        guard count > 0 else { return 0 }
        var sum = 0
        for i in 0..<count {
            sum += abs(Int(a[i]) - Int(b[i]))
        }
        return Double(sum) / Double(count)
    }

    private static func variance(_ gray: [UInt8], width: Int, top: Int, height: Int) -> Double {
        var sum = 0.0
        var sumSquares = 0.0
        var count = 0
        for y in top..<(top + height) {
            for x in 0..<width {
                let v = Double(gray[y * width + x])
                sum += v
                sumSquares += v * v
                count += 1
            }
        }
        guard count > 0 else { return 0 }
        let mean = sum / Double(count)
        return sumSquares / Double(count) - mean * mean
    }

}
