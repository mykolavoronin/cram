import AppKit

extension NSImage {
    /// A stretchable mask that keeps its rounded corners as a visual effect view resizes.
    static func roundedMask(radius: CGFloat) -> NSImage {
        // A continuous corner reaches further along each side than its radius (1.53 times): all of it stays out of the
        // stretched middle, or the shape falls back to a circular arc.
        let inset = (radius * 1.6).rounded(.up)
        let side = inset * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(continuousRect: rect, radius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        image.resizingMode = .stretch
        return image
    }
}
