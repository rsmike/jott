// Draws Jott's app icon and writes it as an asset catalog icon set:
//
//     swift scripts/make_icon.swift App/Assets.xcassets
//
// The icon is the app in miniature: dark Tokyo Drift paper with its faint
// grid, a heading-blue `#` and a caret.

import AppKit

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Everything is laid out on a 1024-point canvas, the way Apple's macOS
/// icon template is: an 824-point rounded plate with room around it for
/// its shadow.
func render(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    bitmap.size = NSSize(width: pixels, height: pixels)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()

    let plate = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: plate, xRadius: 185, yRadius: 185)

    // The plate's shadow. Shadow sizes ignore the scaling above, so they
    // are scaled by hand.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.38)
    shadow.shadowBlurRadius = 24 * scale
    shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
    shadow.set()
    color(0x2A2626).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    shape.addClip()

    // Paper, a little lighter towards the top.
    NSGradient(starting: color(0x3B3637), ending: color(0x242021))?.draw(in: plate, angle: -90)

    // Grid. Left out at the smallest sizes, where it would only be noise.
    if pixels >= 128 {
        color(0xFFFFFF, alpha: 0.05).setFill()
        let pitch = plate.width / 10
        for step in 1..<10 {
            let offset = CGFloat(step) * pitch
            NSRect(x: plate.minX + offset - 1.5, y: plate.minY, width: 3, height: plate.height).fill(using: .sourceOver)
            NSRect(x: plate.minX, y: plate.minY + offset - 1.5, width: plate.width, height: 3).fill(using: .sourceOver)
        }
    }

    // The `#` and the caret, centred as a pair.
    let font = NSFont.monospacedSystemFont(ofSize: 560, weight: .bold)
    let hash = NSAttributedString(string: "#", attributes: [.font: font, .foregroundColor: color(0x58C2FF)])
    let hashSize = hash.size()
    let caretWidth: CGFloat = 52
    let caretHeight: CGFloat = 450
    let gap: CGFloat = 44
    let left = 512 - (hashSize.width + gap + caretWidth) / 2
    // `draw(at:)` takes the bottom-left of the line box. The baseline is
    // the font's descent above that, and a `#` is about as tall as a
    // capital, so this puts the middle of the glyph on the plate's midline.
    let midline: CGFloat = 512
    hash.draw(at: NSPoint(x: left, y: midline - font.capHeight / 2 + font.descender))
    color(0xEBE3DB).setFill()
    NSBezierPath(
        roundedRect: NSRect(x: left + hashSize.width + gap, y: midline - caretHeight / 2, width: caretWidth, height: caretHeight),
        xRadius: caretWidth / 2, yRadius: caretWidth / 2
    ).fill()

    NSGraphicsContext.restoreGraphicsState()

    // A hairline of light around the edge.
    color(0xFFFFFF, alpha: 0.10).setStroke()
    let edge = NSBezierPath(roundedRect: plate.insetBy(dx: 2, dy: 2), xRadius: 183, yRadius: 183)
    edge.lineWidth = 4
    edge.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift make_icon.swift <path to Assets.xcassets>\n".utf8))
    exit(2)
}

let catalog = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconSet = catalog.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)

for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    try render(pixels: pixels).write(to: iconSet.appendingPathComponent("icon_\(pixels).png"))
}

let slots: [(size: Int, scale: Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
let images = slots.map { slot in
    """
        { "idiom" : "mac", "size" : "\(slot.size)x\(slot.size)", "scale" : "\(slot.scale)x", "filename" : "icon_\(slot.size * slot.scale).png" }
    """
}.joined(separator: ",\n")
let info = "\"info\" : { \"author\" : \"xcode\", \"version\" : 1 }"
try "{\n  \"images\" : [\n\(images)\n  ],\n  \(info)\n}\n".write(to: iconSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
try "{\n  \(info)\n}\n".write(to: catalog.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("wrote \(iconSet.path)")
