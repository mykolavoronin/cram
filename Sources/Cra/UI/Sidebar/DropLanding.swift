import AppKit

/// CraCore's SidebarDropLanding on a row or a favorite: animations on top of the view's place, which it has at once, so
/// clicks, layout and the next drag never wait for them.
@MainActor
enum DropLanding {
    static let key = "dropLanding"

    /// Where the picture under the pointer is, in `view`; nil when the drag shows none.
    static func picture(_ info: NSDraggingInfo, in view: NSView) -> CGRect? {
        var frame: CGRect?
        info.enumerateDraggingItems(options: [], for: view, classes: [NSPasteboardItem.self], searchOptions: [:]) { item, _, stop in
            frame = item.draggingFrame
            stop.pointee = true
        }
        return frame
    }

    /// `view`, which is in its place, comes there from `picture`, in its superview's coordinates.
    static func land(_ view: NSView, from picture: CGRect) {
        guard view.window != nil, let landing = SidebarDropLanding.of(picture: picture, place: view.frame, reduceMotion: ReduceMotion.isOn)
        else { return }
        switch landing {
        case .travel(let dx, let dy): travel(view, dx: dx, dy: dy)
        case .grow(let scale): grow(view, from: scale)
        }
    }

    private static func travel(_ view: NSView, dx: CGFloat, dy: CGFloat) {
        guard let layer = view.layer else { return }
        // The way from its old place, if the list's own move has one under way.
        layer.removeAnimation(forKey: "position")
        let move = CABasicAnimation(keyPath: "position")
        move.duration = SidebarListMetrics.duration
        move.timingFunction = SidebarListMetrics.timing
        move.isAdditive = true
        // A flipped superview's layers are y down, as its views are.
        move.fromValue = NSValue(point: NSPoint(x: dx, y: view.superview?.isFlipped == false ? -dy : dy))
        move.toValue = NSValue(point: .zero)
        // Over the rows it passes.
        let front = CABasicAnimation(keyPath: "zPosition")
        front.fromValue = 1
        front.toValue = 1
        front.duration = move.duration
        let group = CAAnimationGroup()
        group.animations = [move, front]
        group.duration = move.duration
        layer.add(group, forKey: key)
    }

    /// `view` grows into its place about its middle (AppKit owns a view's anchor, so the transform carries the middle).
    static func grow(_ view: NSView, from scale: CGFloat? = nil) {
        guard !ReduceMotion.isOn, let layer = view.layer else { return }
        let size = view.bounds.size, a = layer.anchorPoint
        let s = scale ?? SidebarDropLanding.startScale(size)
        let c = CGPoint(x: size.width * (0.5 - a.x), y: size.height * (0.5 - a.y))
        let from = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(c.x, c.y, 0), s, s, 1), -c.x, -c.y, 0)
        let spring = CASpringAnimation(keyPath: "transform", spring: Design.Motion.quick)
        spring.fromValue = NSValue(caTransform3D: from)
        spring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        layer.add(spring, forKey: key)
    }

    /// For scenarios: "travel 0,30", "grow" or "none".
    static func readout(_ view: NSView) -> String {
        guard let a = view.layer?.animation(forKey: key) else { return "none" }
        guard let move = (a as? CAAnimationGroup)?.animations?.first as? CABasicAnimation, let p = (move.fromValue as? NSValue)?.pointValue
        else { return "grow" }
        return "travel \(Int(p.x.rounded())),\(Int(p.y.rounded()))"
    }
}
