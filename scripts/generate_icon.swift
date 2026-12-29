import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: swift generate_icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func drawIcon(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return nil
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS Tahoe / Golden Gate squircle icon container with subtle outer depth
    let pad = size * 0.085
    let bgRect = CGRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let bgRadius = size * 0.225
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: bgRadius, cornerHeight: bgRadius, transform: nil)

    // Multi-stop luminous Liquid Glass gradient backdrop
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let baseColors = [
        CGColor(red: 0.08, green: 0.22, blue: 0.72, alpha: 1.0),
        CGColor(red: 0.14, green: 0.44, blue: 0.96, alpha: 1.0),
        CGColor(red: 0.34, green: 0.72, blue: 1.00, alpha: 1.0)
    ] as CFArray
    if let baseGrad = CGGradient(colorsSpace: colorSpace, colors: baseColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            baseGrad,
            start: CGPoint(x: size * 0.10, y: size * 0.06),
            end: CGPoint(x: size * 0.92, y: size * 0.94),
            options: []
        )
    }

    // Soft overhead ambient glow (refraction feel)
    let glowColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.30),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: size * 0.34, y: size * 0.80),
            startRadius: 0,
            endCenter: CGPoint(x: size * 0.34, y: size * 0.80),
            endRadius: size * 0.58,
            options: []
        )
    }
    ctx.restoreGState()

    // Specular outer glass rim highlight
    ctx.saveGState()
    let rimInset = max(0.75, size * 0.009)
    let rimRect = bgRect.insetBy(dx: rimInset, dy: rimInset)
    let rimPath = CGPath(roundedRect: rimRect, cornerWidth: bgRadius - rimInset, cornerHeight: bgRadius - rimInset, transform: nil)
    ctx.addPath(rimPath)
    ctx.setLineWidth(max(1.0, size * 0.018))
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.34))
    ctx.strokePath()
    ctx.restoreGState()

    // Back layered glass sheet (saved clipboard history stack)
    let backRect = CGRect(x: size * 0.31, y: size * 0.21, width: size * 0.47, height: size * 0.55)
    let backPath = CGPath(roundedRect: backRect, cornerWidth: size * 0.08, cornerHeight: size * 0.08, transform: nil)
    ctx.saveGState()
    ctx.addPath(backPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.26))
    ctx.fillPath()
    ctx.addPath(backPath)
    ctx.setLineWidth(max(0.75, size * 0.012))
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.42))
    ctx.strokePath()
    ctx.restoreGState()

    // Front frosted glass clipboard card
    let sheetRect = CGRect(x: size * 0.21, y: size * 0.16, width: size * 0.49, height: size * 0.58)
    let sheetPath = CGPath(roundedRect: sheetRect, cornerWidth: size * 0.085, cornerHeight: size * 0.085, transform: nil)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.024),
        blur: size * 0.075,
        color: CGColor(red: 0.02, green: 0.10, blue: 0.34, alpha: 0.40)
    )
    ctx.addPath(sheetPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
    ctx.fillPath()
    ctx.restoreGState()

    // Specular edge on front clipboard sheet
    ctx.saveGState()
    ctx.addPath(sheetPath)
    ctx.setLineWidth(max(0.75, size * 0.012))
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.78))
    ctx.strokePath()
    ctx.restoreGState()

    // Glass pill top clip
    let clipRect = CGRect(x: size * 0.345, y: size * 0.695, width: size * 0.22, height: size * 0.105)
    let clipPath = CGPath(roundedRect: clipRect, cornerWidth: size * 0.052, cornerHeight: size * 0.052, transform: nil)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.01),
        blur: size * 0.025,
        color: CGColor(red: 0.05, green: 0.18, blue: 0.55, alpha: 0.32)
    )
    ctx.addPath(clipPath)
    ctx.setFillColor(CGColor(red: 0.12, green: 0.40, blue: 0.94, alpha: 1.0))
    ctx.fillPath()
    ctx.addPath(clipPath)
    ctx.setLineWidth(max(0.6, size * 0.010))
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.50))
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp text lines inside the clipboard sheet
    let lineSpecs: [(CGFloat, CGFloat, CGFloat)] = [
        (0.555, 0.31, 0.96),
        (0.440, 0.27, 0.76),
        (0.325, 0.19, 0.58)
    ]
    let lineHeight = max(1.5, size * 0.044)
    for (yRatio, widthRatio, alpha) in lineSpecs {
        let rect = CGRect(
            x: size * 0.295,
            y: size * yRatio,
            width: size * widthRatio,
            height: lineHeight
        )
        let path = CGPath(
            roundedRect: rect,
            cornerWidth: lineHeight / 2,
            cornerHeight: lineHeight / 2,
            transform: nil
        )
        ctx.addPath(path)
        ctx.setFillColor(CGColor(red: 0.14, green: 0.42, blue: 0.94, alpha: alpha))
        ctx.fillPath()
    }

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

let sizes: [(String, Int)] = [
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

for (filename, px) in sizes {
    guard let pngData = drawIcon(pixelSize: px) else {
        fputs("Failed to generate \(filename)\n", stderr)
        exit(1)
    }
    try pngData.write(to: outputDir.appendingPathComponent(filename))
}
