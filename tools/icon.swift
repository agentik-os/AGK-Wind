// Draws the app icon: D-AGK master, 824 px black tile, 184 px radius, 512 px white symbol on 1024.
import AppKit

@main enum Icon {
    static func main() throws {
        let folder = CommandLine.arguments[1]
        for (points, scale) in [16, 32, 128, 256, 512].flatMap({ p in [(p, 1), (p, 2)] }) {
            let pixels = points * scale, k = CGFloat(pixels) / 1024
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                          samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k),
                         xRadius: 184 * k, yRadius: 184 * k).fill()
            NSColor.white.setFill()
            Glyph.path(in: NSRect(x: 256 * k, y: 256 * k, width: 512 * k, height: 512 * k)).fill()
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder + "/" + name))
        }
    }
}
