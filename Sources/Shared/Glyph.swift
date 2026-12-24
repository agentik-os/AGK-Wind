import AppKit

/// The Wind symbol on the D-AGK 32-unit grid: three gusts, 6 units high, cut on the family diagonal (18.5 : 32).
enum Glyph {
    static func path(in rect: NSRect, gusts: Range<Int> = 0..<3) -> NSBezierPath {
        let unit = rect.width / 32, slant: CGFloat = 6 * 18.5 / 32
        let path = NSBezierPath()
        let all: [(CGFloat, CGFloat, CGFloat)] = [(11, 32, 0), (0, 27, 13), (6, 20, 26)]
        for (left, right, top) in all[gusts] {
            let corners = [(left + slant, top), (right, top), (right - slant, top + 6), (left, top + 6)]
            for (i, c) in corners.enumerated() {
                let point = NSPoint(x: rect.minX + c.0 * unit, y: rect.maxY - c.1 * unit)
                i == 0 ? path.move(to: point) : path.line(to: point)
            }
            path.close()
        }
        return path
    }

    /// Menu bar picture: the symbol in Auto, a single gust in Silent, the symbol cut out of a solid tile in Blast.
    static func menuBar(_ mode: Mode) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            NSColor.black.setFill()
            guard mode == .blast else {
                path(in: rect.insetBy(dx: 2, dy: 2), gusts: mode == .silent ? 1..<2 : 0..<3).fill()
                return true
            }
            let tile = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
            tile.append(path(in: rect.insetBy(dx: 4, dy: 4)))
            tile.windingRule = .evenOdd
            tile.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
