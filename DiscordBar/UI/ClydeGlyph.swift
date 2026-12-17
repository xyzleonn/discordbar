import AppKit

/// Simple chat-bubble glyph with two eyes (Discord style), drawn as a template image.
enum ClydeGlyph {
    static let size = NSSize(width: 18, height: 18)

    static func image(filled: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let bubble = CGPath(roundedRect: CGRect(x: 2.25, y: 5.25, width: 13.5, height: 10.5),
                                cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
            let tail = CGMutablePath()
            tail.move(to: CGPoint(x: 4.5, y: 7))
            tail.addLine(to: CGPoint(x: 4.5, y: 2.25))
            tail.addLine(to: CGPoint(x: 9.5, y: 6))
            tail.closeSubpath()
            let outline = bubble.union(tail)

            ctx.setFillColor(NSColor.black.cgColor)
            ctx.setStrokeColor(NSColor.black.cgColor)
            if filled {
                ctx.addPath(outline)
                ctx.fillPath()
                ctx.setBlendMode(.clear) // cut the eyes out of the shape
            } else {
                ctx.setLineWidth(1.4)
                ctx.addPath(outline)
                ctx.strokePath()
            }
            ctx.fillEllipse(in: CGRect(x: 6.1, y: 8.6, width: 2.1, height: 3.3))
            ctx.fillEllipse(in: CGRect(x: 9.8, y: 8.6, width: 2.1, height: 3.3))
            return true
        }
        image.isTemplate = true
        return image
    }
}
