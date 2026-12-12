#!/usr/bin/env swift
//
// Swallow icon generator.
//
// The swallow is a flat black-ink mark generated with GPT-Image-2 and cleaned
// into two assets:
//   swallow-ink.png    detailed mark: white belly / wing stripe / eye are holes
//   swallow-solid.png  small-size mark: belly and wing filled, tail fork kept
// It is placed on an Apple-style white squircle with a soft printed-paper
// shadow and a fine rim.
//
// Run from anywhere:  swift Support/make-icons.swift
//
import AppKit
import CoreGraphics
import Foundation
import ImageIO

let designSize: CGFloat = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let supportDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

func loadImage(_ name: String) -> CGImage {
    let url = supportDir.appendingPathComponent(name) as CFURL
    guard let src = CGImageSourceCreateWithURL(url, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fatalError("Cannot read \(name)")
    }
    return image
}

let detailedBird = loadImage("swallow-ink.png")
let solidBird = loadImage("swallow-solid.png")

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
}

func makeContext(_ width: Int, _ height: Int) -> CGContext {
    CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

func savePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encoding failed")
    }
    try! data.write(to: url)
}

/// Apple-style superellipse; n=5 gives the continuous macOS squircle corner.
func squircle(rect: CGRect, exponent: CGFloat = 5) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX, cy = rect.midY
    let a = rect.width / 2, b = rect.height / 2
    let steps = 480
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * .pi * 2
        let ct = cos(t), st = sin(t)
        let x = cx + a * copysign(pow(abs(ct), 2 / exponent), ct)
        let y = cy + b * copysign(pow(abs(st), 2 / exponent), st)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

func drawTile(_ ctx: CGContext, size: Int) {
    let bounds = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(rect: bounds)

    // Printed-paper shadow outside the tile.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 15), blur: 30, color: color(0, 0, 0, 0.20))
    ctx.addPath(shape)
    ctx.setFillColor(color(0.95, 0.95, 0.96, 1))
    ctx.fillPath()
    ctx.restoreGState()

    // A second, tighter contact shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 9, color: color(0, 0, 0, 0.08))
    ctx.addPath(shape)
    ctx.setFillColor(color(1, 1, 1, 1))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()

    let paper = CGGradient(colorsSpace: colorSpace, colors: [
        color(1, 1, 1, 1),
        color(0.985, 0.985, 0.99, 1),
        color(0.94, 0.945, 0.955, 1)
    ] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(paper, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

    let cornerLight = CGGradient(colorsSpace: colorSpace, colors: [
        color(1, 1, 1, 0.75), color(1, 1, 1, 0)
    ] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(
        cornerLight,
        startCenter: CGPoint(x: 285, y: 235),
        startRadius: 0,
        endCenter: CGPoint(x: 285, y: 235),
        endRadius: 520,
        options: []
    )

    // A faint warm-neutral bottom shade, like a sheet of paper.
    let bottomShade = CGGradient(colorsSpace: colorSpace, colors: [
        color(0.82, 0.83, 0.85, 0), color(0.82, 0.83, 0.85, 0.08)
    ] as CFArray, locations: [0.55, 1])!
    ctx.drawLinearGradient(bottomShade, start: CGPoint(x: 512, y: 500), end: CGPoint(x: 512, y: 924), options: [])

    // Hairline rim, kept inside the tile.
    ctx.addPath(shape)
    ctx.setStrokeColor(color(0.79, 0.80, 0.83, 0.85))
    ctx.setLineWidth(2)
    ctx.strokePath()
    ctx.restoreGState()
}

func drawBird(_ ctx: CGContext, size: Int) {
    // At 16/32/32@2x the white cutouts become mud; use the filled mark. At
    // 64 and above the belly and wing stripe read clearly.
    let bird = size >= 64 ? detailedBird : solidBird
    let maxWidth: CGFloat = 660
    let maxHeight: CGFloat = 660
    let scale = min(maxWidth / CGFloat(bird.width), maxHeight / CGFloat(bird.height))
    let width = CGFloat(bird.width) * scale
    let height = CGFloat(bird.height) * scale
    let rect = CGRect(
        x: (designSize - width) / 2,
        y: (designSize - height) / 2 + 6,
        width: width,
        height: height
    )
    ctx.interpolationQuality = .high
    // The context is y-down for vector design coordinates; CGImage rows are
    // already top-down, so flip the image locally to keep the bird upright.
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(bird, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
    ctx.restoreGState()
}

func drawAppIcon(size: Int, to url: URL) {
    let ctx = makeContext(size, size)
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: 1, y: -1)
    let scale = CGFloat(size) / designSize
    ctx.scaleBy(x: scale, y: scale)

    drawTile(ctx, size: size)
    drawBird(ctx, size: size)

    savePNG(ctx.makeImage()!, to: url)
}

/// Menu bar template. The tail notch is preserved so it still reads as a
/// swallow at 20pt; the belly is filled so the glyph stays solid.
func drawMenuIcon(pixelSize: Int, to url: URL) {
    let ctx = makeContext(pixelSize, pixelSize)
    ctx.translateBy(x: 0, y: CGFloat(pixelSize))
    ctx.scaleBy(x: 1, y: -1)

    let margin = CGFloat(pixelSize) * 0.06
    let available = CGFloat(pixelSize) - margin * 2
    let scale = min(available / CGFloat(solidBird.width), available / CGFloat(solidBird.height))
    let width = CGFloat(solidBird.width) * scale
    let height = CGFloat(solidBird.height) * scale
    let rect = CGRect(
        x: (CGFloat(pixelSize) - width) / 2,
        y: (CGFloat(pixelSize) - height) / 2,
        width: width,
        height: height
    )
    ctx.interpolationQuality = .high
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(solidBird, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
    ctx.restoreGState()
    savePNG(ctx.makeImage()!, to: url)
}

// Build the .icns from direct vector/raster renders at each size.
let iconset = FileManager.default.temporaryDirectory
    .appendingPathComponent("Swallow-\(UUID().uuidString).iconset", isDirectory: true)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]
for (name, size) in specs {
    drawAppIcon(size: size, to: iconset.appendingPathComponent(name))
}

let icns = supportDir.appendingPathComponent("AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try! iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
    fatalError("iconutil failed with status \(iconutil.terminationStatus)")
}
try? FileManager.default.removeItem(at: iconset)

// A 512px preview for the repository/readme and a quick visual check.
drawAppIcon(size: 512, to: supportDir.appendingPathComponent("icon-preview.png"))
drawMenuIcon(pixelSize: 20, to: supportDir.appendingPathComponent("MenuBarSwallow.png"))
drawMenuIcon(pixelSize: 40, to: supportDir.appendingPathComponent("MenuBarSwallow@2x.png"))

print("Updated \(icns.path)")
print("Updated \(supportDir.appendingPathComponent("icon-preview.png").path)")
print("Updated \(supportDir.appendingPathComponent("MenuBarSwallow.png").path)")
print("Updated \(supportDir.appendingPathComponent("MenuBarSwallow@2x.png").path)")
