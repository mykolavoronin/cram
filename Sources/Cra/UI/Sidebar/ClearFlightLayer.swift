import AppKit
import CraCore

/// The icons of the tabs Clear takes, on their way to the magnifying glass where they can be found again (ClearFlight).
/// They fly over the sidebar while the rows close up under them; nothing waits for them, and with Reduce Motion, or with
/// no magnifying glass in sight, there are none.
@MainActor
enum ClearFlights {
    /// What the last Clear sent, for scenarios.
    private(set) static var debugLast = "none"
    private static var flying: [CALayer] = []

    /// Called before the tabs go, while their rows still stand. Returns the take-off, for after.
    static func prepare(_ tabs: [UUID], ui: SidebarUIState) -> () -> Void {
        debugLast = "none"
        guard !ReduceMotion.isOn, let button = SidebarTopBarView.searchFrame(ui: ui) else { return {} }
        let icons = SpaceListView.shownIcons(of: tabs, ui: ui).prefix(ClearFlight.most)
        guard !icons.isEmpty else { return {} }
        return {
            guard let host = SidebarTopBarView.searchWindow(ui: ui)?.contentView, let layer = host.layer else { return }
            flying.forEach { $0.removeFromSuperlayer() }
            flying = icons.enumerated().map { i, icon in
                fly(icon.image, from: middle(icon.frame, in: host), to: middle(button, in: host), after: ClearFlight.start(i, of: icons.count), over: layer)
            }
            debugLast = "icons=\(icons.count) landing=\(Int(ClearFlight.landing * 1000))ms"
        }
    }

    /// A frame on screen's middle, in the layer of `host`.
    private static func middle(_ frame: NSRect, in host: NSView) -> CGPoint {
        guard let window = host.window else { return .zero }
        let p = host.convert(window.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY)), from: nil)
        return host.convertToLayer(p)
    }

    private static func fly(_ image: NSImage, from: CGPoint, to: CGPoint, after delay: TimeInterval, over host: CALayer) -> CALayer {
        let side = ClearFlight.disc
        let disc = CALayer()
        disc.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        disc.position = to
        disc.cornerRadius = side / 2
        disc.backgroundColor = NSColor.white.cgColor
        disc.shadowColor = NSColor.black.cgColor
        disc.shadowOpacity = 0.18
        disc.shadowRadius = 3
        disc.shadowOffset = .zero
        disc.shadowPath = CGPath(ellipseIn: disc.bounds, transform: nil)
        // At rest it is gone, so no frame shows it before it leaves or after it lands.
        disc.opacity = 0
        disc.zPosition = 1000
        let scale = host.contentsScale
        let icon = CALayer()
        icon.frame = disc.bounds.insetBy(dx: 4, dy: 4)
        icon.contentsScale = scale
        icon.contentsGravity = .resizeAspect
        icon.contents = image.layerContents(forContentsScale: scale)
        disc.addSublayer(icon)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        host.addSublayer(disc)
        CATransaction.setCompletionBlock { [weak disc] in
            disc?.removeFromSuperlayer()
            MainActor.assumeIsolated { flying.removeAll { $0 === disc } }
        }
        let times = ClearFlight.times()
        func keys(_ path: String, _ values: [Any]) -> CAKeyframeAnimation {
            let a = CAKeyframeAnimation(keyPath: path)
            a.values = values
            a.keyTimes = times.map { NSNumber(value: $0 / ClearFlight.duration) }
            a.calculationMode = .linear
            return a
        }
        let group = CAAnimationGroup()
        group.animations = [
            keys("position", times.map { NSValue(point: ClearFlight.position(at: $0, from: from, to: to)) }),
            keys("transform.scale", times.map { ClearFlight.scale(at: $0) }),
            keys("opacity", times.map { ClearFlight.opacity(at: $0) }),
        ]
        group.duration = ClearFlight.duration
        group.beginTime = host.convertTime(CACurrentMediaTime(), from: nil) + delay
        disc.add(group, forKey: "clear")
        CATransaction.commit()
        return disc
    }
}
