import Foundation

/// The sidebar on its way in or out, or to another width. It takes its place on the shared Settle spring
/// (`Design.Motion.settle`), as the panes and the chat do: it sets off gently, is there in about a third of a second and
/// stops there, without going past the window's edge. Pressed again on the way, it turns around from the speed it has
/// instead of stopping dead. Elena asked for it on 25 Dec 2026, over Arc's 85 ms and Cra's 260 ms curve (SidebarMotion),
/// which a slide with a duration of its own still takes.
public struct SidebarTravel: Sendable, Equatable {
    public enum Style: Sendable, Equatable {
        /// Settle, already moving at `velocity`, in ways per second.
        case spring(velocity: Double)
        /// SidebarMotion's curve over `duration`.
        case curve(duration: TimeInterval)
    }

    public private(set) var clock: SettleClock
    public let style: Style
    public let duration: TimeInterval

    /// `slide`: the time asked for; nil for the spring. With Reduce Motion on it is there at once.
    public init(started: TimeInterval, slide: TimeInterval? = nil, velocity: Double = 0, reduceMotion: Bool = false) {
        clock = SettleClock(started: started)
        if reduceMotion {
            style = .curve(duration: 0)
            duration = 0
        } else if let slide {
            style = .curve(duration: slide)
            duration = slide
        } else {
            style = .spring(velocity: velocity)
            duration = Design.Motion.settle.arrival(velocity: velocity)
        }
    }

    /// The share of the way at a display frame, or nil once it is there. Timed from its first drawn frame, as
    /// SidebarMotion.Slide is (#1957). Turning around, it first goes on a little the old way: below 0.
    public mutating func progress(atFrame frame: TimeInterval, interval: TimeInterval) -> Double? {
        let t = clock.elapsed(atFrame: frame, interval: interval)
        guard t < duration else { return nil }
        return progress(at: t)
    }

    private func progress(at t: TimeInterval) -> Double {
        switch style {
        case .spring(let v): Design.Motion.settle.value(at: t, velocity: v)
        case .curve(let d): SidebarMotion.progress(at: t, duration: d)
        }
    }

    /// The speed for the next travel, `way` points long, when this one, `covering` points long, is replaced at `now`. A
    /// speed towards the new place is held to what the spring can stop there.
    public func handedOn(now: TimeInterval, covering: Double, way: Double) -> Double {
        guard case .spring(let v) = style, abs(way) >= 1, clock.origin != nil else { return 0 }
        let t = clock.elapsed(now: now)
        guard t < duration else { return 0 }
        let points = Design.Motion.settle.velocity(at: t, velocity: v) * covering
        return min(Self.fastest, max(-Self.fastestBack, points / way))
    }

    static let fastest = 8.0, fastestBack = 60.0
}
