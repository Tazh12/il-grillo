#!/usr/bin/env swift
import AppKit

let outputDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp"
let iconsetPath = "\(outputDir)/IlGrillo.iconset"
let icnsPath = "\(outputDir)/AppIcon.icns"

try? FileManager.default.removeItem(atPath: iconsetPath)
try! FileManager.default.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

// icon_NxN.png  and  icon_NxN@2x.png pairs required by iconutil
let entries: [(filename: String, size: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for entry in entries {
    let px = entry.size
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: px, height: px).fill()

    let fontSize = CGFloat(px) * 0.78
    let font = NSFont.systemFont(ofSize: fontSize)
    let attrs: [NSAttributedString.Key: Any] = [.font: font]
    let str = NSAttributedString(string: "🦗", attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: (CGFloat(px) - sz.width) / 2, y: (CGFloat(px) - sz.height) / 2))

    NSGraphicsContext.restoreGraphicsState()

    let png = rep.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(entry.filename)"))
}

let result = Process()
result.launchPath = "/usr/bin/iconutil"
result.arguments = ["-c", "icns", "-o", icnsPath, iconsetPath]
result.launch()
result.waitUntilExit()

if result.terminationStatus == 0 {
    print("✅ Icon created: \(icnsPath)")
} else {
    print("❌ iconutil failed")
    exit(1)
}
