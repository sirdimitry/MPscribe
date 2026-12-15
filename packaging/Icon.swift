import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(pixels) / 1024)
        transform.concat()
        let shape = NSBezierPath(roundedRect: NSRect(x: 96, y: 96, width: 832, height: 832), xRadius: 188, yRadius: 188)
        let top = NSColor(srgbRed: 0.19, green: 0.71, blue: 1, alpha: 1)
        let bottom = NSColor(srgbRed: 0.10, green: 0.19, blue: 0.77, alpha: 1)
        NSGradient(starting: bottom, ending: top)!.draw(in: shape, angle: 73)
        NSColor.white.setFill()
        for (index, h) in [144, 340, 544, 264, 422, 236, 114].enumerated() {
            let frame = NSRect(x: 210 + index*91, y: 512-h/2, width: 58, height: h)
            NSBezierPath(roundedRect: frame, xRadius: 29, yRadius: 29).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(size)x\(size)\(suffix).png"
        try image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
