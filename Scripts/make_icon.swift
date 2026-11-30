// DisplayShift — instant display arrangement for macOS.
// Copyright (C) 2026 Christos Bouronikos
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.

#!/usr/bin/env swift
//
//  make_icon.swift
//  DisplayShift
//
//  Renders the DisplayShift app icon programmatically with Core Graphics and
//  writes the complete modern macOS AppIcon set (10 PNGs, opaque, square)
//  plus the asset catalog Contents.json.
//
//  Usage:
//      swift Scripts/make_icon.swift
//
//  Design language:
//      - Dark graphite background, restrained vertical gradient.
//      - External display: system blue (#0A84FF) with a darker blue stroke.
//      - Built-in display: neutral gray (#8E959F), MacBook panel aspect ratio.
//      - White bidirectional swap arrow above the pair.
//      - No text, no alpha channel; macOS applies the rounded-corner mask.
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - Design tokens

private let canvasSize: CGFloat = 1024
private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

private enum Palette {
    static let backgroundTop: UInt32 = 0x3A3D43
    static let backgroundBottom: UInt32 = 0x2B2D31

    static let monitorBlue: UInt32 = 0x0A84FF
    static let monitorStroke: UInt32 = 0x0A66C9
    static let monitorPanelTop: UInt32 = 0x2B93FF
    static let monitorPanelBottom: UInt32 = 0x0A78E6
    static let monitorStand: UInt32 = 0x0A6CD4

    static let laptopGray: UInt32 = 0x8E959F
    static let laptopStroke: UInt32 = 0x6B727C
    static let laptopPanelTop: UInt32 = 0x9AA1AB
    static let laptopPanelBottom: UInt32 = 0x848B95
    static let laptopBase: UInt32 = 0x6E757E
    static let laptopNotch: UInt32 = 0x5C636C

    static let arrow: UInt32 = 0xFFFFFF
}

private struct Geometry {
    // External display: 480 x 300 = 16:10, 46.9% of the canvas width.
    static let monitorBody = CGRect(x: 452, y: 302, width: 480, height: 300)
    static let monitorBodyRadius: CGFloat = 26
    static let monitorPanel = CGRect(x: 472, y: 322, width: 440, height: 260)
    static let monitorPanelRadius: CGFloat = 16
    static let monitorNeck = CGRect(x: 662, y: 253, width: 60, height: 58)
    static let monitorBase = CGRect(x: 587, y: 238, width: 210, height: 15)

    // Built-in display: 300 x 195 = 1.54:1, MacBook panel proportions.
    static let laptopBody = CGRect(x: 92, y: 253, width: 300, height: 195)
    static let laptopBodyRadius: CGFloat = 18
    static let laptopPanel = CGRect(x: 106, y: 279, width: 272, height: 155)
    static let laptopPanelRadius: CGFloat = 10
    static let laptopBase = CGRect(x: 86, y: 238, width: 312, height: 15)
    static let laptopNotch = CGRect(x: 220, y: 259, width: 44, height: 9)

    // Bidirectional swap arrow, centered above the displays.
    static let arrowCenterY: CGFloat = 704
    static let arrowLeftTip: CGFloat = 356
    static let arrowRightTip: CGFloat = 668
    static let arrowHeadLength: CGFloat = 74
    static let arrowHeadHalfHeight: CGFloat = 56
    static let arrowShaftThickness: CGFloat = 42
}

// MARK: - Helpers

private enum IconError: Error, CustomStringConvertible {
    case contextCreationFailed
    case imageCreationFailed
    case destinationCreationFailed(URL)
    case finalizeFailed(URL)

    var description: String {
        switch self {
        case .contextCreationFailed: return "Unable to create a bitmap context."
        case .imageCreationFailed: return "Unable to create a CGImage from the bitmap context."
        case .destinationCreationFailed(let url): return "Unable to create an image destination at \(url.path)."
        case .finalizeFailed(let url): return "Unable to finalize the PNG at \(url.path)."
        }
    }
}

private func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    let red = CGFloat((hex >> 16) & 0xFF) / 255
    let green = CGFloat((hex >> 8) & 0xFF) / 255
    let blue = CGFloat(hex & 0xFF) / 255
    return CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
}

private func makeContext(size: Int) throws -> CGContext {
    // noneSkipLast keeps the bitmap opaque so the PNG is written without an
    // alpha channel, as required by macOS app icon assets.
    let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue
    guard let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: sRGB,
        bitmapInfo: bitmapInfo
    ) else {
        throw IconError.contextCreationFailed
    }
    context.setShouldAntialias(true)
    context.setAllowsAntialiasing(true)
    context.interpolationQuality = .high
    return context
}

private func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

private func paintLinearGradient(
    _ context: CGContext,
    from start: CGPoint,
    to end: CGPoint,
    colors: [CGColor],
    locations: [CGFloat]
) {
    guard let gradient = CGGradient(
        colorsSpace: sRGB,
        colors: colors as CFArray,
        locations: locations
    ) else { return }
    context.drawLinearGradient(gradient, start: start, end: end, options: [])
}

/// Fills a rounded rectangle with the single soft shadow used throughout the
/// icon (offset -8, alpha 0.15) and then adds a restrained inner top highlight
/// and bottom shade for depth.
private func paintDisplayBody(
    _ context: CGContext,
    rect: CGRect,
    radius: CGFloat,
    fill: CGColor,
    stroke: CGColor
) {
    let path = roundedPath(rect, radius)

    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -8),
        blur: 22,
        color: CGColor(gray: 0, alpha: 0.15)
    )
    context.setFillColor(fill)
    context.addPath(path)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(path)
    context.clip()
    paintLinearGradient(
        context,
        from: CGPoint(x: rect.midX, y: rect.maxY),
        to: CGPoint(x: rect.midX, y: rect.maxY - 56),
        colors: [CGColor(gray: 1, alpha: 0.16), CGColor(gray: 1, alpha: 0)],
        locations: [0, 1]
    )
    paintLinearGradient(
        context,
        from: CGPoint(x: rect.midX, y: rect.minY),
        to: CGPoint(x: rect.midX, y: rect.minY + 46),
        colors: [CGColor(gray: 0, alpha: 0.18), CGColor(gray: 0, alpha: 0)],
        locations: [0, 1]
    )
    context.restoreGState()

    let inset: CGFloat = 3
    let strokePath = roundedPath(rect.insetBy(dx: inset, dy: inset), max(radius - inset, 2))
    context.saveGState()
    context.setStrokeColor(stroke)
    context.setLineWidth(inset * 2)
    context.addPath(strokePath)
    context.strokePath()
    context.restoreGState()
}

// MARK: - Composition

private func drawBackground(_ context: CGContext) {
    paintLinearGradient(
        context,
        from: CGPoint(x: canvasSize / 2, y: canvasSize),
        to: CGPoint(x: canvasSize / 2, y: 0),
        colors: [color(Palette.backgroundTop), color(Palette.backgroundBottom)],
        locations: [0, 1]
    )

    // Very faint top sheen so the graphite plate does not read as flat.
    guard let sheen = CGGradient(
        colorsSpace: sRGB,
        colors: [CGColor(gray: 1, alpha: 0.07), CGColor(gray: 1, alpha: 0)] as CFArray,
        locations: [0, 1]
    ) else { return }
    context.drawRadialGradient(
        sheen,
        startCenter: CGPoint(x: canvasSize / 2, y: 960),
        startRadius: 0,
        endCenter: CGPoint(x: canvasSize / 2, y: 960),
        endRadius: 660,
        options: []
    )
}

private func drawContactShadow(_ context: CGContext) {
    context.saveGState()
    context.setShadow(
        offset: .zero,
        blur: 34,
        color: CGColor(gray: 0, alpha: 0.45)
    )
    context.setFillColor(CGColor(gray: 0, alpha: 0.16))
    context.fillEllipse(in: CGRect(x: 200, y: 228, width: 624, height: 28))
    context.restoreGState()
}

private func drawMonitor(_ context: CGContext) {
    // Stand base and neck sit behind the panel.
    for part in [Geometry.monitorBase, Geometry.monitorNeck] {
        let path = roundedPath(part, part.height <= 16 ? 7 : 6)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -6),
            blur: 16,
            color: CGColor(gray: 0, alpha: 0.15)
        )
        context.setFillColor(color(Palette.monitorStand))
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
    }

    // Subtle top highlight on the stand base.
    context.saveGState()
    context.addPath(roundedPath(Geometry.monitorBase, 7))
    context.clip()
    context.setFillColor(CGColor(gray: 1, alpha: 0.10))
    context.fill(CGRect(
        x: Geometry.monitorBase.minX,
        y: Geometry.monitorBase.maxY - 3,
        width: Geometry.monitorBase.width,
        height: 3
    ))
    context.restoreGState()

    paintDisplayBody(
        context,
        rect: Geometry.monitorBody,
        radius: Geometry.monitorBodyRadius,
        fill: color(Palette.monitorBlue),
        stroke: color(Palette.monitorStroke)
    )

    // Screen panel with a barely-there vertical sheen.
    let panelPath = roundedPath(Geometry.monitorPanel, Geometry.monitorPanelRadius)
    context.saveGState()
    context.addPath(panelPath)
    context.clip()
    paintLinearGradient(
        context,
        from: CGPoint(x: Geometry.monitorPanel.midX, y: Geometry.monitorPanel.maxY),
        to: CGPoint(x: Geometry.monitorPanel.midX, y: Geometry.monitorPanel.minY),
        colors: [color(Palette.monitorPanelTop), color(Palette.monitorPanelBottom)],
        locations: [0, 1]
    )
    context.restoreGState()
}

private func drawLaptop(_ context: CGContext) {
    // Laptop deck / foot.
    let basePath = roundedPath(Geometry.laptopBase, 7.5)
    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -6),
        blur: 16,
        color: CGColor(gray: 0, alpha: 0.15)
    )
    context.setFillColor(color(Palette.laptopBase))
    context.addPath(basePath)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(basePath)
    context.clip()
    context.setFillColor(CGColor(gray: 1, alpha: 0.12))
    context.fill(CGRect(
        x: Geometry.laptopBase.minX,
        y: Geometry.laptopBase.maxY - 2,
        width: Geometry.laptopBase.width,
        height: 2
    ))
    context.restoreGState()

    paintDisplayBody(
        context,
        rect: Geometry.laptopBody,
        radius: Geometry.laptopBodyRadius,
        fill: color(Palette.laptopGray),
        stroke: color(Palette.laptopStroke)
    )

    // Neutral screen panel.
    let panelPath = roundedPath(Geometry.laptopPanel, Geometry.laptopPanelRadius)
    context.saveGState()
    context.addPath(panelPath)
    context.clip()
    paintLinearGradient(
        context,
        from: CGPoint(x: Geometry.laptopPanel.midX, y: Geometry.laptopPanel.maxY),
        to: CGPoint(x: Geometry.laptopPanel.midX, y: Geometry.laptopPanel.minY),
        colors: [color(Palette.laptopPanelTop), color(Palette.laptopPanelBottom)],
        locations: [0, 1]
    )
    context.restoreGState()

    // Thin bottom bezel with a small centered notch hint.
    context.saveGState()
    context.setFillColor(color(Palette.laptopNotch))
    context.addPath(roundedPath(Geometry.laptopNotch, Geometry.laptopNotch.height / 2))
    context.fillPath()
    context.restoreGState()
}

private func drawArrow(_ context: CGContext) {
    let centerY = Geometry.arrowCenterY
    let left = Geometry.arrowLeftTip
    let right = Geometry.arrowRightTip
    let headLength = Geometry.arrowHeadLength
    let headHalfHeight = Geometry.arrowHeadHalfHeight
    let halfShaft = Geometry.arrowShaftThickness / 2

    let leftBase = left + headLength
    let rightBase = right - headLength

    // A single non-self-intersecting outline avoids winding-rule artifacts
    // where the shaft meets the arrowheads.
    let path = CGMutablePath()
    path.move(to: CGPoint(x: left, y: centerY))
    path.addLine(to: CGPoint(x: leftBase, y: centerY + headHalfHeight))
    path.addLine(to: CGPoint(x: leftBase, y: centerY + halfShaft))
    path.addLine(to: CGPoint(x: rightBase, y: centerY + halfShaft))
    path.addLine(to: CGPoint(x: rightBase, y: centerY + headHalfHeight))
    path.addLine(to: CGPoint(x: right, y: centerY))
    path.addLine(to: CGPoint(x: rightBase, y: centerY - headHalfHeight))
    path.addLine(to: CGPoint(x: rightBase, y: centerY - halfShaft))
    path.addLine(to: CGPoint(x: leftBase, y: centerY - halfShaft))
    path.addLine(to: CGPoint(x: leftBase, y: centerY - headHalfHeight))
    path.closeSubpath()

    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -6),
        blur: 18,
        color: CGColor(gray: 0, alpha: 0.28)
    )
    context.setFillColor(color(Palette.arrow))
    context.addPath(path)
    context.fillPath()
    context.restoreGState()

    // Rounded joins soften the arrowhead tips without changing the silhouette.
    context.saveGState()
    context.setStrokeColor(color(Palette.arrow))
    context.setLineWidth(9)
    context.setLineJoin(.round)
    context.addPath(path)
    context.strokePath()
    context.restoreGState()
}

private func renderMaster() throws -> CGImage {
    let context = try makeContext(size: Int(canvasSize))
    drawBackground(context)
    drawContactShadow(context)
    drawMonitor(context)
    drawLaptop(context)
    drawArrow(context)

    guard let image = context.makeImage() else {
        throw IconError.imageCreationFailed
    }
    return image
}

// MARK: - Output

private func downscaled(_ master: CGImage, to size: Int) throws -> CGImage {
    guard size != master.width else { return master }
    let context = try makeContext(size: size)
    context.interpolationQuality = .high
    context.draw(master, in: CGRect(x: 0, y: 0, width: CGFloat(size), height: CGFloat(size)))
    guard let image = context.makeImage() else {
        throw IconError.imageCreationFailed
    }
    return image
}

private func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw IconError.destinationCreationFailed(url)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw IconError.finalizeFailed(url)
    }
}

private func imageDimensions(at url: URL) -> (width: Int, height: Int, hasAlpha: Bool)? {
    guard
        let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        let width = properties[kCGImagePropertyPixelWidth] as? Int,
        let height = properties[kCGImagePropertyPixelHeight] as? Int
    else { return nil }
    let hasAlpha = (properties[kCGImagePropertyHasAlpha] as? Bool) ?? false
    return (width, height, hasAlpha)
}

private let contentsJSON = """
{
  "images" : [
    {
      "filename" : "icon_16.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "16x16"
    },
    {
      "filename" : "icon_16@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "16x16"
    },
    {
      "filename" : "icon_32.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "32x32"
    },
    {
      "filename" : "icon_32@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "32x32"
    },
    {
      "filename" : "icon_128.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "128x128"
    },
    {
      "filename" : "icon_128@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "128x128"
    },
    {
      "filename" : "icon_256.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "256x256"
    },
    {
      "filename" : "icon_256@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "256x256"
    },
    {
      "filename" : "icon_512.png",
      "idiom" : "mac",
      "scale" : "1x",
      "size" : "512x512"
    },
    {
      "filename" : "icon_512@2x.png",
      "idiom" : "mac",
      "scale" : "2x",
      "size" : "512x512"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""

private func main() throws {
    let scriptURL = URL(fileURLWithPath: #filePath).standardizedFileURL
    let repoRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
    let assetSetURL = repoRoot
        .appendingPathComponent("Resources/Assets.xcassets/AppIcon.appiconset", isDirectory: true)

    try FileManager.default.createDirectory(at: assetSetURL, withIntermediateDirectories: true)

    let master = try renderMaster()

    let renditions: [(filename: String, pixels: Int)] = [
        ("icon_16.png", 16),
        ("icon_16@2x.png", 32),
        ("icon_32.png", 32),
        ("icon_32@2x.png", 64),
        ("icon_128.png", 128),
        ("icon_128@2x.png", 256),
        ("icon_256.png", 256),
        ("icon_256@2x.png", 512),
        ("icon_512.png", 512),
        ("icon_512@2x.png", 1024)
    ]

    for rendition in renditions {
        let url = assetSetURL.appendingPathComponent(rendition.filename)
        let image = try downscaled(master, to: rendition.pixels)
        try writePNG(image, to: url)

        guard let dimensions = imageDimensions(at: url) else {
            throw IconError.finalizeFailed(url)
        }
        let alphaState = dimensions.hasAlpha ? "ALPHA PRESENT" : "no alpha"
        print("\(rendition.filename): \(dimensions.width)x\(dimensions.height), \(alphaState)")
    }

    let contentsURL = assetSetURL.appendingPathComponent("Contents.json")
    try contentsJSON.write(to: contentsURL, atomically: true, encoding: .utf8)
    print("Contents.json written (\(renditions.count) image entries).")
}

do {
    try main()
} catch {
    FileHandle.standardError.write("make_icon: \(error)\n".data(using: .utf8)!)
    exit(1)
}
