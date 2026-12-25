import QuartzCore

extension CASpringAnimation {
    /// A shared spring (`Design.Motion.quick`, `.settle`, `.lively`) on a layer's `keyPath`, as long as it takes to rest.
    /// With Reduce Motion on, don't move the layer at all: fade (`Design.Motion.fade`).
    convenience init(keyPath: String, spring: Design.Spring) {
        self.init(keyPath: keyPath)
        mass = 1
        stiffness = spring.stiffness
        damping = spring.friction
        duration = settlingDuration
    }
}
