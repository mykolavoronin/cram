import AppKit
import CraCore

/// A part's picture with its parts on layers of their own, so they can move (PartIcon.moves).
@MainActor
final class PartIconView: NSView {
    private let icon: PartIcon
    private var layers: [String: CALayer] = [:]

    /// The picture is fitted into `frame`: 60 x 48 pt is its own size.
    init(_ icon: PartIcon, frame: NSRect, accent: NSColor) {
        self.icon = icon
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        let board = PartIcon.board, outer = PartIconImage.outer
        let scale = min(frame.width / board.width, frame.height / board.height)
        let canvas = CALayer()
        canvas.bounds = CGRect(origin: .zero, size: board)
        canvas.position = CGPoint(x: frame.width / 2, y: frame.height / 2)
        canvas.transform = CATransform3DMakeScale(scale, scale, 1)
        layer?.addSublayer(canvas)
        for part in icon.parts {
            let group = CALayer()
            // Three pixels to a point stays sharp on a Retina screen as the tile grows.
            group.contents = PartIconImage.render(part, of: icon, accent: accent, pixels: max(1, scale) * 3)
            group.bounds = CGRect(origin: .zero, size: outer.size)
            group.anchorPoint = CGPoint(x: (part.pivot.x - outer.minX) / outer.width, y: (part.pivot.y - outer.minY) / outer.height)
            group.position = part.pivot
            canvas.addSublayer(group)
            layers[part.name] = group
        }
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    /// Under the pointer the picture leans and grows about its middle, from where it is, and its drawing plays once; it
    /// stays put with Reduce Motion on.
    func lean(_ leans: Bool) {
        guard !ReduceMotion.isOn, let layer else { return }
        let angle = CGFloat(leans ? AddPaneMenu.lean * .pi / 180 : 0), scale = CGFloat(leans ? AddPaneMenu.growth : 1)
        let x = (0.5 - layer.anchorPoint.x) * layer.bounds.width, y = (0.5 - layer.anchorPoint.y) * layer.bounds.height
        let up = leans ? -AddPaneMenu.rise : 0
        let turned = CGAffineTransform(translationX: -x, y: -y).concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: x, y: y + up))
        let target = CATransform3DMakeAffineTransform(turned)
        let move = CASpringAnimation(keyPath: "transform", spring: Design.Motion.quick)
        move.fromValue = NSValue(caTransform3D: layer.presentation()?.transform ?? layer.transform)
        move.toValue = NSValue(caTransform3D: target)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = target
        layer.add(move, forKey: "lean")
        CATransaction.commit()
        if leans { play() }
    }

    /// The drawing's own movement, once. Nothing moves with Reduce Motion on.
    func play() {
        guard !ReduceMotion.isOn else { return }
        for move in icon.moves { if let layer = layers[move.part] { play(move, on: layer) } }
    }

    private func play(_ move: PartIcon.PartMove, on layer: CALayer) {
        let radians = { (degrees: Double) in degrees * .pi / 180 }
        func add(_ animation: CAAnimation, _ key: String) {
            if move.delay > 0 {
                animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + move.delay
                animation.fillMode = .backwards
            }
            layer.add(animation, forKey: key)
        }
        func spring(_ keyPath: String, from: Double, to: Double) {
            guard from != to else { return }
            let animation = CASpringAnimation(keyPath: keyPath, spring: Design.Motion.settle)
            animation.fromValue = from
            animation.toValue = to
            add(animation, keyPath)
        }
        func keys(_ keyPath: String, _ values: [Double], _ seconds: Double) {
            let animation = CAKeyframeAnimation(keyPath: keyPath)
            animation.values = values
            animation.duration = seconds
            animation.timingFunctions = values.dropFirst().map { _ in CAMediaTimingFunction(name: .easeInEaseOut) }
            add(animation, keyPath)
        }
        switch move.move {
        case .enter(let dx, let dy, let degrees, let scale):
            spring("transform.translation.x", from: dx, to: 0)
            spring("transform.translation.y", from: dy, to: 0)
            spring("transform.rotation.z", from: radians(degrees), to: 0)
            spring("transform.scale", from: scale, to: 1)
        case .appear(let dx, let dy):
            spring("transform.translation.x", from: dx, to: 0)
            spring("transform.translation.y", from: dy, to: 0)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = PartIcon.fadeTime
            add(fade, "opacity")
        case .spin:
            keys("transform.rotation.z", [0, 2 * Double.pi], PartIcon.spinTime)
        case .flip:
            // Edge on halfway, twice: over, and back up.
            keys("transform.scale.y", [1, -1, 1], PartIcon.spinTime)
        case .shake(let degrees):
            keys("transform.rotation.z", [0, 1, -1, 1, -1, 0.5, 0].map { radians(degrees * $0) }, PartIcon.ringTime)
        case .hop(let heights):
            keys("transform.translation.y", [0] + heights.flatMap { [-$0, 0] }, PartIcon.hopTime)
        case .travel(let places):
            let stops = [CGPoint.zero] + places + [.zero]
            keys("transform.translation.x", stops.map { Double($0.x) }, PartIcon.writeTime)
            keys("transform.translation.y", stops.map { Double($0.y) }, PartIcon.writeTime)
        case .wipe:
            wipe(layer)
        }
    }

    private func wipe(_ layer: CALayer) {
        let cover = CALayer()
        cover.backgroundColor = .black
        cover.anchorPoint = .zero
        cover.bounds = layer.bounds
        layer.mask = cover
        let animation = CABasicAnimation(keyPath: "bounds.size.width")
        animation.fromValue = 0
        animation.toValue = layer.bounds.width
        animation.duration = PartIcon.writeTime
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        cover.add(animation, forKey: "wipe")
    }
}
