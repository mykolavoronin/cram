import Foundation

public extension Design {
    /// A spring by its response (seconds of one swing, undamped) and damping (1: no overshoot), the two numbers SwiftUI's
    /// `.spring(response:dampingFraction:)` takes, with what Core Animation asks for instead. The shared ones are in
    /// `Design.Motion`.
    struct Spring: Equatable, Sendable {
        public let response: Double, damping: Double

        public init(response: Double, damping: Double) { (self.response, self.damping) = (response, damping) }

        /// `CASpringAnimation.stiffness` and `.damping`, for a mass of 1.
        public var stiffness: Double { pow(2 * .pi / response, 2) }
        public var friction: Double { 4 * .pi * damping / response }

        /// Where it is `time` seconds after starting from 0 towards 1.
        public func value(at time: Double) -> Double {
            guard time > 0 else { return 0 }
            let w = 2 * .pi / response
            guard damping < 1 else { return 1 - exp(-w * time) * (1 + w * time) }
            let wd = w * (1 - damping * damping).squareRoot()
            return 1 - exp(-damping * w * time) * (cos(wd * time) + damping * w / wd * sin(wd * time))
        }

        /// How far past its place it goes, as a part of the way there.
        public var overshoot: Double {
            damping < 1 ? exp(-.pi * damping / (1 - damping * damping).squareRoot()) : 0
        }
    }
}
