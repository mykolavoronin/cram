import Foundation

/// A shared spring that takes over a movement already under way, for what is laid out on every frame (the sidebar, a pane
/// beside the page) and can't be left to Core Animation.
public extension Design.Spring {
    /// Where it is `time` seconds after starting from 0 towards 1, already moving at `velocity` (ways per second,
    /// negative away from its place).
    func value(at time: Double, velocity: Double) -> Double { motion(at: time, velocity: velocity).value }

    /// How fast it moves then, in ways per second.
    func velocity(at time: Double, velocity: Double = 0) -> Double { motion(at: time, velocity: velocity).velocity }

    /// When it first gets to its place, near enough that nobody sees the rest (0.2 % of the way).
    func arrival(velocity: Double = 0) -> Double {
        let step = 1.0 / 1000
        var t = step
        while t < 2, value(at: t, velocity: velocity) < 0.998 { t += step }
        return t
    }

    private func motion(at time: Double, velocity v: Double) -> (value: Double, velocity: Double) {
        guard time > 0 else { return (0, v) }
        let w = 2 * .pi / response
        guard damping < 1 else {
            let c = w - v, e = exp(-w * time)
            return (1 - e * (1 + c * time), e * (w * (1 + c * time) - c))
        }
        let a = damping * w, wd = w * (1 - damping * damping).squareRoot(), b = (a - v) / wd
        let e = exp(-a * time), cosine = cos(wd * time), sine = sin(wd * time)
        return (1 - e * (cosine + b * sine), e * (a * (cosine + b * sine) + wd * (sine - b * cosine)))
    }
}
