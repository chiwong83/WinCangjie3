#!/usr/bin/env swift
// Generates a crisp macOS Retina monochrome menu bar icon (icon.tiff) showing "倉"
// Run automatically on macOS by scripts/build_and_install.sh

import Cocoa

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: make_icon.swift <output_icon.tiff>\n", stderr)
    exit(1)
}
let outPath = args[1]

func renderIcon(pixelSize: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: 18, height: 18)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 1.0, y: 1.0, width: 16.0, height: 16.0)
    let path = NSBezierPath(roundedRect: rect, xRadius: 3.2, yRadius: 3.2)
    path.lineWidth = 1.25
    NSColor.black.setStroke()
    path.stroke()

    let font = NSFont(name: "PingFangHK-Semibold", size: 11.5)
        ?? NSFont(name: "PingFangTC-Semibold", size: 11.5)
        ?? NSFont.systemFont(ofSize: 11.5, weight: .semibold)

    let glyph = "倉" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.black
    ]
    let textSize = glyph.size(withAttributes: attrs)
    let drawPoint = NSPoint(
        x: (18.0 - textSize.width) / 2.0,
        y: (18.0 - textSize.height) / 2.0 + 0.3
    )
    glyph.draw(at: drawPoint, withAttributes: attrs)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let img = NSImage(size: NSSize(width: 18, height: 18))
img.addRepresentation(renderIcon(pixelSize: 18)) // 1x
img.addRepresentation(renderIcon(pixelSize: 36)) // 2x Retina

guard let tiffData = img.tiffRepresentation else {
    fputs("Failed to generate TIFF icon data\n", stderr)
    exit(1)
}

try tiffData.write(to: URL(fileURLWithPath: outPath))
print("Generated menu bar icon: \(outPath)")
