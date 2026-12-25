import CoreGraphics
import Foundation

/// A split's pane picked up by its handle, with the Add button on (after Dia's, Elena's recording of 25 Dec 2026 at 50 fps; Arc
/// shows a dark card with the tab's name). The pane itself comes out: it shrinks to two thirds under the hand, hangs from
/// it and swings a little as it is carried, its foot behind, and hangs straight again when the hand rests. Its place stays
/// open, and it grows back into the one where it is let go.
public struct PaneLift: Equatable, Sendable {
    /// Of its own size while it is carried, and the time to get there and back.
    public static let scale: CGFloat = 0.66, shrink: TimeInterval = 0.2, land: TimeInterval = 0.22
    /// The pages under it show through a little.
    public static let opacity: Double = 0.97
    /// The most it leans, in degrees, and the hand's speed for that in points a second.
    public static let mostLean: Double = 3.5, fullSpeed: Double = 900
    /// How long the lean takes to follow the hand, most of the way.
    static let follow: TimeInterval = 0.09

    /// Where the hand holds the pane, as a share of its size.
    public let hold: CGPoint
    /// Degrees, positive with the foot to the right.
    public private(set) var lean: Double = 0
    private var x: CGFloat
    private let started: TimeInterval
    private var last: TimeInterval

    /// The hand took the pane `frame` at `point`, both y up.
    public init(frame: CGRect, at point: CGPoint, time: TimeInterval) {
        func share(_ v: CGFloat, _ low: CGFloat, _ length: CGFloat) -> CGFloat { length > 0 ? min(1, max(0, (v - low) / length)) : 0.5 }
        hold = CGPoint(x: share(point.x, frame.minX, frame.width), y: share(point.y, frame.minY, frame.height))
        x = point.x
        started = time
        last = time
    }

    /// The next display frame, the hand at `x`.
    public mutating func step(x now: CGFloat, time: TimeInterval) {
        let passed = time - last
        guard passed > 0 else { return }
        let speed = Double(now - x) / passed
        let wanted = -max(-1, min(1, speed / Self.fullSpeed)) * Self.mostLean
        lean += (wanted - lean) * (1 - exp(-passed / Self.follow))
        x = now
        last = time
    }

    /// Its size at `time`, easing out.
    public func size(at time: TimeInterval) -> CGFloat {
        1 - (1 - Self.scale) * Self.eased((time - started) / Self.shrink)
    }

    /// On its way down `time` after it was let go: 0 in the hand, 1 in its place.
    public static func landed(_ time: TimeInterval) -> CGFloat { eased(time / land) }

    /// The hand's point in the pane once it is in its place `frame`.
    public func rest(in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + hold.x * frame.width, y: frame.minY + hold.y * frame.height)
    }

    private static func eased(_ t: Double) -> CGFloat {
        let left = 1 - min(1, max(0, t))
        return CGFloat(1 - left * left * left)
    }
}

extension SplitPaneMove {
    /// Letting go now changes how the panes stand, not only their order, so the empty place says how.
    public var turns: Bool {
        switch target {
        case .home, .place: false
        case .stack, .line, .flip: true
        }
    }
}
