import CoreGraphics
import Foundation

/// Clear shows where the tabs went: each one's icon lifts off on a white disc, rises past the search button's height, comes
/// down into it and shrinks away (Dia; Elena, 25 Dec 2026, "the animation small things"). Followed frame by frame on her
/// recording (13.47.16 at 39.9 s): across, a critically damped spring; upwards a quicker one that goes 7 % too far, which
/// makes the arc. Both start together, with no first frame at rest.
public enum ClearFlight {
    public static let duration: TimeInterval = 0.42
    /// When the first icon is in the glass: the moment a sound goes with.
    public static let landing: TimeInterval = 0.3
    /// Between one tab's start and the next one's, less when there are many: the last leaves by `lastStart`.
    static let stagger: TimeInterval = 0.06
    static let lastStart: TimeInterval = 0.3
    /// More icons than this at once read as noise; the rows still go.
    public static let most = 8
    public static let disc: CGFloat = 22
    static let grown: CGFloat = 26 / 22

    private static let across = 14.0
    private static let up = 20.4, upDamping = 0.636

    public static func start(_ index: Int, of count: Int) -> TimeInterval {
        Double(index) * min(stagger, count > 1 ? lastStart / Double(count - 1) : stagger)
    }

    public static func position(at t: TimeInterval, from: CGPoint, to: CGPoint) -> CGPoint {
        let x = 1 - (1 + across * t) * exp(-across * t)
        let damped = up * (1 - upDamping * upDamping).squareRoot()
        let y = 1 - exp(-upDamping * up * t) * (cos(damped * t) + upDamping * up / damped * sin(damped * t))
        return CGPoint(x: from.x + (to.x - from.x) * x, y: from.y + (to.y - from.y) * y)
    }

    /// Of `disc`: up to 26 pt while it rises, then down to a fifth inside the button.
    public static func scale(at t: TimeInterval) -> CGFloat {
        let grow = 1 + (grown - 1) * min(1, t / 0.08)
        let shrink = max(0, min(1, (t - 0.17) / (duration - 0.17)))
        return grow + (0.2 - grow) * shrink
    }

    /// It goes in the last frames, when it is no bigger than the glass.
    public static func opacity(at t: TimeInterval) -> Double { max(0, min(1, (duration - t) / 0.06)) }

    /// When each of `steps` + 1 equal keyframes is, for Core Animation.
    public static func times(steps: Int = 26) -> [TimeInterval] { (0...steps).map { duration * Double($0) / Double(steps) } }
}
