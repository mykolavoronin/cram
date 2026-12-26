import CoreGraphics
import Foundation

/// A pane bending like paper into its picture beside Add, and out of it again (after Dia's, Elena's recording of
/// 25 Dec 2026: the end by the picture goes first, the far end trails). The pane's picture is cut into level strips, and
/// each strip's two edges have a place at every moment; between them it is a trapezoid, so the sides stay one smooth curve.
public struct PaneGenie: Equatable, Sendable {
    /// The pane and its picture in one space, y up. The picture lies above the pane's middle.
    public let pane: CGRect, picture: CGRect

    public init(pane: CGRect, picture: CGRect) {
        self.pane = pane
        self.picture = picture
    }

    public static let strips = 40
    public static let duration: TimeInterval = 0.45
    /// The far end starts this share of the way after the near one.
    static let trail = 0.45
    /// How much sooner the sides are where they go than the height is.
    static let narrowing = 1.4
    /// Frames worked out ahead, one for each of a 120 Hz screen.
    public static let frames = Int(duration * 120)

    /// A level edge across the paper.
    public struct Edge: Equatable, Sendable {
        public var left: CGFloat, right: CGFloat, y: CGFloat
        public var width: CGFloat { right - left }

        public init(left: CGFloat, right: CGFloat, y: CGFloat) {
            (self.left, self.right, self.y) = (left, right, y)
        }
    }

    /// The edge `depth` of the way down the paper (0 its top, 1 its bottom), `time` of the way into the picture (0...1).
    public func edge(depth: Double, time: Double) -> Edge {
        let own = min(1, max(0, time * (1 + Self.trail) - depth * Self.trail))
        // Slow at both ends, so it lifts off and lands without a jerk. It narrows before it rises.
        func eased(_ t: Double) -> Double { t * t * (3 - 2 * t) }
        let rise = eased(own), narrow = eased(min(1, own * Self.narrowing))
        func between(_ a: CGFloat, _ b: CGFloat, _ way: Double) -> CGFloat { a + (b - a) * CGFloat(way) }
        return Edge(left: between(pane.minX, picture.minX, narrow), right: between(pane.maxX, picture.maxX, narrow),
                    y: between(pane.maxY - CGFloat(depth) * pane.height, picture.maxY - CGFloat(depth) * picture.height, rise))
    }

    /// What takes a strip, `size` large about its own middle, onto the trapezoid between `top` and `bottom`:
    /// (x, y) goes to (a·x + b·y + c, e·y + f) / (d·y + 1).
    public struct Projection: Equatable, Sendable {
        public var a, b, c, d, e, f: CGFloat

        public init(size: CGSize, top: Edge, bottom: Edge) {
            let half = size.height / 2
            let k = (bottom.width - top.width) / max(0.001, bottom.width + top.width)
            a = top.width * (1 + k) / size.width
            d = k / half
            let topX = (top.left + top.right) / 2 * (1 + k), bottomX = (bottom.left + bottom.right) / 2 * (1 - k)
            c = (topX + bottomX) / 2
            b = (topX - bottomX) / size.height
            let topY = top.y * (1 + k), bottomY = bottom.y * (1 - k)
            f = (topY + bottomY) / 2
            e = (topY - bottomY) / size.height
        }

        public func place(_ p: CGPoint) -> CGPoint {
            let w = d * p.y + 1
            return CGPoint(x: (a * p.x + b * p.y + c) / w, y: (e * p.y + f) / w)
        }
    }

    /// How far down the paper strip `index` (0 at the top) begins and ends: a little under the next one, so no seam shows.
    public static func depths(strip index: Int) -> ClosedRange<Double> {
        let n = Double(strips)
        return Double(index) / n...min(1, (Double(index) + 1.15) / n)
    }

    public func size(strip index: Int) -> CGSize {
        let depths = Self.depths(strip: index)
        return CGSize(width: pane.width, height: pane.height * CGFloat(depths.upperBound - depths.lowerBound))
    }

    /// Strip `index` at `time`.
    public func projection(strip index: Int, time: Double) -> Projection {
        let depths = Self.depths(strip: index)
        return Projection(size: size(strip: index), top: edge(depth: depths.lowerBound, time: time), bottom: edge(depth: depths.upperBound, time: time))
    }

    /// How much of the paper still shows: near the end it gives way to the picture itself.
    public static func opacity(time: Double) -> Double { min(1, max(0, (1 - time) / 0.12)) }
}
