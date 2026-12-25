import AppKit

/// What stands at the end of a row whose tab an Autopilot task works in (TaskMarkLook): three dots while it works, one when it
/// asks something or has news. The three draw together into the one.
@MainActor
final class TaskMarkView: NSView {
    private let pill = CALayer()
    private let dots = (0..<3).map { _ in CALayer() }
    private var mark = AutopilotRowNotes.Mark.none
    private var colors = SidebarColors()

    init() {
        super.init(frame: NSRect(origin: .zero, size: TaskMarkLook.pill))
        wantsLayer = true
        for layer in [pill] + dots {
            layer.actions = ["position": NSNull(), "bounds": NSNull(), "backgroundColor": NSNull(), "opacity": NSNull(), "cornerRadius": NSNull(), "borderWidth": NSNull()]
            self.layer?.addSublayer(layer)
        }
        pill.position = CGPoint(x: TaskMarkLook.pill.width / 2, y: TaskMarkLook.pill.height / 2)
        for dot in dots {
            dot.bounds.size = CGSize(width: TaskMarkLook.dot, height: TaskMarkLook.dot)
            dot.cornerRadius = TaskMarkLook.dot / 2
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private var works: Bool { mark == .working }

    func show(_ mark: AutopilotRowNotes.Mark, colors: SidebarColors) {
        guard mark != self.mark || colors != self.colors else { return }
        let was = self.mark, wasShown = was != .none && superview != nil && !isHidden && window != nil
        (self.mark, self.colors) = (mark, colors)
        place()
        beat()
        guard was != mark, wasShown, (was == .working) != works else { return }
        gather(toOne: !works)
    }

    /// It comes into the row: it grows into place.
    func appear() {
        guard window != nil, !ReduceMotion.isOn, let layer else { return }
        let middle = CGPoint(x: bounds.midX, y: bounds.midY), small: CGFloat = 0.5
        let grow = CASpringAnimation(keyPath: "transform", spring: Design.Motion.lively)
        grow.fromValue = CATransform3DScale(CATransform3DMakeTranslation(middle.x * (1 - small), middle.y * (1 - small), 0), small, small, 1)
        grow.toValue = CATransform3DIdentity
        layer.add(grow, forKey: "appear")
    }

    /// Where everything rests for the mark.
    private func place() {
        let size = works ? TaskMarkLook.pill : CGSize(width: TaskMarkLook.single, height: TaskMarkLook.single)
        pill.bounds.size = size
        pill.cornerRadius = size.height / 2
        pill.backgroundColor = (works ? colors.selectedFill : NSColor.controlAccentColor).cgColor
        pill.borderColor = colors.separator.cgColor
        pill.borderWidth = works ? 1 : 0
        for (dot, centre) in zip(dots, TaskMarkLook.centres) {
            dot.position = works ? centre : pill.position
            dot.backgroundColor = colors.textPrimary.cgColor
            dot.opacity = works ? 1 : 0
        }
    }

    private func beat() {
        for (n, dot) in dots.enumerated() {
            dot.removeAnimation(forKey: "beat")
            guard works, window != nil, !ReduceMotion.isOn else { continue }
            let wave = CAKeyframeAnimation(keyPath: "opacity")
            wave.values = [TaskMarkLook.low, 1, TaskMarkLook.low, TaskMarkLook.low]
            wave.keyTimes = [0, 0.25, 0.55, 1]
            wave.duration = TaskMarkLook.beat
            wave.beginTime = CACurrentMediaTime() + Double(n) * TaskMarkLook.lag
            wave.fillMode = .backwards
            wave.repeatCount = .infinity
            dot.add(wave, forKey: "beat")
        }
    }

    /// The pill closes over its dots into one, or opens again.
    private func gather(toOne: Bool) {
        let wide = CGRect(origin: .zero, size: TaskMarkLook.pill)
        let one = CGRect(x: 0, y: 0, width: TaskMarkLook.single, height: TaskMarkLook.single)
        let fill = CABasicAnimation(keyPath: "backgroundColor")
        fill.fromValue = (toOne ? colors.selectedFill : NSColor.controlAccentColor).cgColor
        fill.duration = Design.Motion.fade
        pill.add(fill, forKey: "fill")
        guard !ReduceMotion.isOn else { return }
        for (path, from, to) in [("bounds", NSValue(rect: toOne ? wide : one), NSValue(rect: toOne ? one : wide)),
                                 ("cornerRadius", NSNumber(value: Double((toOne ? wide : one).height / 2)), NSNumber(value: Double((toOne ? one : wide).height / 2)))] as [(String, NSValue, NSValue)] {
            let change = CASpringAnimation(keyPath: path, spring: Design.Motion.settle)
            change.fromValue = from
            change.toValue = to
            pill.add(change, forKey: path)
        }
        for (dot, centre) in zip(dots, TaskMarkLook.centres) {
            let move = CASpringAnimation(keyPath: "position", spring: Design.Motion.settle)
            move.fromValue = NSValue(point: toOne ? centre : pill.position)
            move.toValue = NSValue(point: toOne ? pill.position : centre)
            dot.add(move, forKey: "position")
            guard toOne else { continue }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.duration = Design.Motion.fade
            dot.add(fade, forKey: "fade")
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        beat()
    }
}
