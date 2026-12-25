import AppKit
import CraCore

/// PartIcon's drawings as images, vector at any size.
@MainActor
enum PartIconImage {
    /// The drawing in a space's `accent`, fitted into `size` and centred. Its colours are its own, so it is no template.
    static func picture(_ icon: PartIcon, size: NSSize, accent: NSColor, dark: Bool) -> NSImage {
        let layers = icon.parts.flatMap(\.layers).compactMap { fill($0, accent: accent, dark: dark) }
        return drawn(grid: PartIcon.grid, size: size) { ctx in
            for (path, colour) in layers {
                ctx.addPath(path)
                ctx.setFillColor(colour)
                ctx.fillPath()
            }
        }
    }

    /// A layer's outline and colour.
    static func fill(_ layer: PartIcon.Layer, accent: NSColor, dark: Bool) -> (path: CGPath, colour: CGColor)? {
        guard let path = PartIcon.cgPath(layer.path) else { return nil }
        let a = accent.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        let c = PartIcon.colour(layer.role, accent: RGB(Double(a.redComponent), Double(a.greenComponent), Double(a.blueComponent)), dark: dark)
        return (path, CGColor(srgbRed: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: 1))
    }

    /// The one-colour version, a template the row tints.
    static func glyph(_ icon: PartIcon, points: CGFloat = 16) -> NSImage? {
        guard let path = PartIcon.cgPath(icon.glyph) else { return nil }
        let image = drawn(grid: PartIcon.glyphGrid, size: NSSize(width: points, height: points)) { ctx in
            ctx.addPath(path)
            ctx.setLineWidth(CGFloat(PartIcon.glyphStroke))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setStrokeColor(.black)
            ctx.strokePath()
        }
        image.isTemplate = true
        return image
    }

    private static func drawn(grid: Double, size: NSSize, _ draw: @escaping (CGContext) -> Void) -> NSImage {
        NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let side = min(rect.width, rect.height)
            ctx.translateBy(x: rect.midX - side / 2, y: rect.midY - side / 2)
            ctx.scaleBy(x: side / CGFloat(grid), y: side / CGFloat(grid))
            draw(ctx)
            return true
        }
    }
}
