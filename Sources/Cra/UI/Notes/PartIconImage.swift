import AppKit
import CraCore

/// PartIcon's pictures as images.
@MainActor
enum PartIconImage {
    /// Room for the shadows around the board, in its points.
    static let margin: CGFloat = 8
    /// The board with that room, as `render` draws it.
    static var outer: CGRect { CGRect(origin: .zero, size: PartIcon.board).insetBy(dx: -margin, dy: -margin) }

    /// One part over `outer`, `pixels` to a point of the board, with the shadows that fall from it.
    static func render(_ part: PartIcon.Part, of icon: PartIcon, accent: NSColor, pixels: CGFloat) -> CGImage? {
        guard let art = NSImage(data: Data(icon.svg(part, accent: rgb(accent)).utf8)), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: Int((outer.width * pixels).rounded(.up)), height: Int((outer.height * pixels).rounded(.up)),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ctx.scaleBy(x: pixels, y: pixels)
        let board = NSRect(x: margin, y: margin, width: PartIcon.board.width, height: PartIcon.board.height)
        // A shadow's offset and blur are in pixels whatever the scale. The layer makes it fall from the whole part, not each path.
        let shadows: [(drop: CGFloat, blur: CGFloat, alpha: CGFloat)] = part.casts ? [(2.4, 4.8, 0.17), (0.5, 1.1, 0.28)] : [(0, 0, 0)]
        for (drop, blur, alpha) in shadows {
            ctx.saveGState()
            if alpha > 0 {
                ctx.setShadow(offset: CGSize(width: 0, height: -drop * pixels), blur: blur * pixels,
                              color: CGColor(srgbRed: 0.157, green: 0.118, blue: 0.059, alpha: alpha))
            }
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            art.draw(in: board, from: .zero, operation: .sourceOver, fraction: 1)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    /// The one-colour version, a template the row tints.
    static func glyph(_ icon: PartIcon, points: CGFloat = 16) -> NSImage? {
        guard let image = NSImage(data: Data(icon.glyphSVG.utf8)) else { return nil }
        image.size = NSSize(width: points, height: points)
        image.isTemplate = true
        return image
    }

    private static func rgb(_ colour: NSColor) -> RGB {
        guard let c = colour.usingColorSpace(.sRGB) else { return RGB(0.5, 0.5, 0.5) }
        return RGB(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }
}
