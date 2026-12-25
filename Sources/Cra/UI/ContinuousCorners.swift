import AppKit
import SwiftUI

/// Rounded rects with Arc's and macOS's continuous corner, for what is drawn or outlined by a path. `NSBezierPath` and
/// `CGPath` round with circular arcs, which part from a layer's or SwiftUI's continuous corner of the same radius.
extension CGPath {
    static func continuous(_ rect: CGRect, radius: CGFloat) -> CGPath {
        Path(roundedRect: rect, cornerRadius: radius, style: .continuous).cgPath
    }
}

extension NSBezierPath {
    convenience init(continuousRect rect: NSRect, radius: CGFloat) {
        self.init(cgPath: .continuous(rect, radius: radius))
    }
}
