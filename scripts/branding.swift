// Generates the app icon, the AppIcon asset set and the README banner.
// Run from the repo root:  swiftc scripts/branding.swift -o /tmp/branding && /tmp/branding
import AppKit

let blurple1 = NSColor(srgbRed: 0.51, green: 0.56, blue: 0.98, alpha: 1)
let blurple2 = NSColor(srgbRed: 0.28, green: 0.32, blue: 0.77, alpha: 1)

func bitmap(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> NSBitmapImageRep {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let gc = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("bitmap") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = gc
    draw(gc.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func write(_ rep: NSBitmapImageRep, _ path: String) {
    guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
    try? data.write(to: URL(fileURLWithPath: path))
}

func gradient(_ colors: [NSColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil)!
}

/// Chat bubble with two eyes, in an 18 x 18 design grid.
func glyphPath(eyes: Bool) -> CGPath {
    let bubble = CGPath(roundedRect: CGRect(x: 2.25, y: 5.25, width: 13.5, height: 10.5), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: 4.5, y: 7)); tail.addLine(to: CGPoint(x: 4.5, y: 2.25))
    tail.addLine(to: CGPoint(x: 9.5, y: 6)); tail.closeSubpath()
    return bubble.union(tail)
}

func drawGlyph(_ ctx: CGContext, center: CGPoint, height: CGFloat, alpha: CGFloat = 1, filled: Bool = true, lineWidth: CGFloat = 1.4) {
    let k = height / 13.5
    ctx.saveGState()
    ctx.translateBy(x: center.x - 9 * k, y: center.y - 9 * k)
    ctx.scaleBy(x: k, y: k)
    let outline = glyphPath(eyes: true)
    if filled {
        ctx.addPath(outline)
        ctx.addEllipse(in: CGRect(x: 6.1, y: 8.6, width: 2.1, height: 3.3))
        ctx.addEllipse(in: CGRect(x: 9.8, y: 8.6, width: 2.1, height: 3.3))
        ctx.clip(using: .evenOdd)
        ctx.setAlpha(alpha)
        ctx.drawLinearGradient(gradient([blurple1, blurple2]), start: CGPoint(x: 9, y: 16), end: CGPoint(x: 9, y: 2), options: [])
    } else {
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(alpha).cgColor)
        ctx.setLineWidth(lineWidth)
        ctx.addPath(outline); ctx.strokePath()
        ctx.setFillColor(NSColor.white.withAlphaComponent(alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: 6.1, y: 8.6, width: 2.1, height: 3.3))
        ctx.fillEllipse(in: CGRect(x: 9.8, y: 8.6, width: 2.1, height: 3.3))
    }
    ctx.restoreGState()
}

func drawIcon(_ ctx: CGContext, rect: CGRect) {
    let r = rect.width * 0.225
    let shape = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    ctx.drawLinearGradient(gradient([NSColor(srgbRed: 0.13, green: 0.17, blue: 0.32, alpha: 1),
                                     NSColor(srgbRed: 0.04, green: 0.05, blue: 0.10, alpha: 1)]),
                           start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // soft glow behind the glyph
    ctx.drawRadialGradient(gradient([blurple2.withAlphaComponent(0.45), blurple2.withAlphaComponent(0)]),
                           startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                           endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: rect.width * 0.5, options: [])
    ctx.restoreGState()
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.setLineWidth(max(1, rect.width * 0.008))
    ctx.addPath(shape); ctx.strokePath()
    drawGlyph(ctx, center: CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.01), height: rect.height * 0.5)
}

func text(_ s: String, at p: CGPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor, kern: CGFloat = 0) {
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                .foregroundColor: color, .kern: kern]
    NSAttributedString(string: s, attributes: attrs).draw(at: p)
}

// MARK: Output

let iconDir = "DiscordBar/Resources/Assets.xcassets/AppIcon.appiconset"
let master = 1024
write(bitmap(master, master) { drawIcon($0, rect: CGRect(x: 100, y: 100, width: 824, height: 824)) }, "docs/img/icon.png")

var images: [String] = []
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = points * scale
    let name = "icon_\(points)@\(scale)x.png"
    write(bitmap(px, px) { ctx in
        let inset = CGFloat(px) * 100 / 1024
        drawIcon(ctx, rect: CGRect(x: inset, y: inset, width: CGFloat(px) - 2 * inset, height: CGFloat(px) - 2 * inset))
    }, "\(iconDir)/\(name)")
    images.append(#"{"filename":"\#(name)","idiom":"mac","scale":"\#(scale)x","size":"\#(points)x\#(points)"}"#)
}
try? """
{"images":[\(images.joined(separator: ","))],"info":{"author":"xcode","version":1}}
""".write(toFile: "\(iconDir)/Contents.json", atomically: true, encoding: .utf8)

let W = 2000, H = 600
write(bitmap(W, H) { ctx in
    let card = CGPath(roundedRect: CGRect(x: 0, y: 0, width: W, height: H), cornerWidth: 48, cornerHeight: 48, transform: nil)
    ctx.addPath(card); ctx.clip()
    ctx.drawLinearGradient(gradient([NSColor(srgbRed: 0.09, green: 0.14, blue: 0.27, alpha: 1),
                                     NSColor(srgbRed: 0.04, green: 0.05, blue: 0.09, alpha: 1)]),
                           start: CGPoint(x: 0, y: CGFloat(H)), end: CGPoint(x: CGFloat(W) * 0.8, y: 0),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    drawGlyph(ctx, center: CGPoint(x: 1760, y: 300), height: 420, alpha: 0.09, filled: false, lineWidth: 0.45)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: NSColor.black.withAlphaComponent(0.55).cgColor)
    drawIcon(ctx, rect: CGRect(x: 100, y: 170, width: 260, height: 260))
    ctx.restoreGState()
    text("DiscordBar", at: CGPoint(x: 400, y: 318), size: 130, weight: .semibold, color: NSColor(white: 0.96, alpha: 1), kern: -2)
    text("Dein Discord-Call in der Menüleiste: Mute, Deafen und Pings mit einem Klick",
         at: CGPoint(x: 404, y: 262), size: 37, weight: .regular, color: NSColor(srgbRed: 0.68, green: 0.72, blue: 0.86, alpha: 1))
    text("SWIFT · SWIFTUI  /  OFFIZIELLE LOKALE RPC  /  NUR KEYCHAIN",
         at: CGPoint(x: 404, y: 130), size: 27, weight: .bold, color: blurple1, kern: 3)
}, "docs/img/banner.png")
print("ok")
