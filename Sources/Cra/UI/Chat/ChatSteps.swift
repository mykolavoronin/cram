import AppKit

/// The line over an answer, "Worked for 14 sec", or what a task does now. With steps under it a click opens and closes them.
@MainActor
final class ChatSteps: NSView {
    private let label = NSTextField(labelWithString: ""), list = NSTextField(wrappingLabelWithString: "")
    private let chevron = CAShapeLayer()
    private(set) var isOpen = false
    private(set) var count = 0
    /// The line was pressed; by how much the steps grew or shrank.
    var onToggle: (CGFloat) -> Void = { _ in }

    init(zoom: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        label.font = .systemFont(ofSize: ChatLook.body * zoom, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        list.isSelectable = true
        list.isHidden = true
        addSubview(label)
        addSubview(list)
        let size = ChatLook.chevron, path = CGMutablePath()
        path.addLines(between: [.zero, CGPoint(x: size.width, y: size.height / 2), CGPoint(x: 0, y: size.height)])
        chevron.path = path
        chevron.bounds = CGRect(origin: .zero, size: size)
        chevron.fillColor = nil
        chevron.lineWidth = ChatLook.chevronLine
        chevron.lineCap = .round
        chevron.lineJoin = .round
        layer?.addSublayer(chevron)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func show(_ line: String, steps: [AutopilotRun.Step]) {
        label.stringValue = line
        if steps.count != count {
            count = steps.count
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = ChatLook.stepSpacing
            let words = steps.map { $0.approved ? L10n.tr("\($0.text) (you allowed this)") : $0.text }.joined(separator: "\n")
            list.attributedStringValue = NSAttributedString(string: words, attributes: [
                .font: NSFont.systemFont(ofSize: ChatLook.small), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style])
        }
        chevron.isHidden = count == 0
        needsLayout = true
    }

    private func listHeight(_ width: CGFloat) -> CGFloat {
        ceil(list.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    func height(width: CGFloat) -> CGFloat {
        ChatLook.workedHeight + (isOpen && count > 0 ? listHeight(width) + ChatLook.answerGap : 0)
    }

    override func layout() {
        super.layout()
        let line = label.intrinsicContentSize, room = ChatLook.chevronGap + ChatLook.chevron.width
        label.frame = NSRect(x: 0, y: 0, width: min(ceil(line.width), max(0, bounds.width - room)), height: line.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        chevron.position = CGPoint(x: label.frame.maxX + ChatLook.chevronGap + ChatLook.chevron.width / 2, y: label.frame.midY)
        CATransaction.commit()
        if isOpen { list.frame = NSRect(x: 0, y: ChatLook.workedHeight, width: bounds.width, height: listHeight(bounds.width)) }
    }

    func toggle() {
        guard count > 0 else { return }
        let before = height(width: bounds.width)
        isOpen.toggle()
        list.isHidden = !isOpen
        let angle: CGFloat = isOpen ? .pi / 2 : 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        chevron.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        CATransaction.commit()
        if !ReduceMotion.isOn {
            let turn = CASpringAnimation(keyPath: "transform.rotation.z", spring: Design.Motion.settle)
            (turn.fromValue, turn.toValue) = (.pi / 2 - angle, angle)
            chevron.add(turn, forKey: "turn")
        }
        needsLayout = true
        if isOpen, let layer = list.layer { ChatRow.fade(layer, from: 0, to: 1) }
        onToggle(height(width: bounds.width) - before)
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance { chevron.strokeColor = NSColor.secondaryLabelColor.cgColor }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    /// The line takes the click; the steps under it can be selected.
    private func isLine(_ point: NSPoint) -> Bool { count > 0 && point.y < ChatLook.workedHeight && point.x < chevron.frame.maxX + ChatLook.chevronGap }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit != nil && isLine(convert(point, from: superview)) ? self : hit
    }
    override func mouseDown(with event: NSEvent) {
        if !isLine(convert(event.locationInWindow, from: nil)) { super.mouseDown(with: event) }
    }
    override func mouseUp(with event: NSEvent) { if isLine(convert(event.locationInWindow, from: nil)) { toggle() } }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { count > 0 ? .disclosureTriangle : .staticText }
    override func accessibilityLabel() -> String? { label.stringValue }
    override func accessibilityValue() -> Any? { count > 0 ? NSNumber(value: isOpen) : label.stringValue }
    override func accessibilityPerformPress() -> Bool {
        guard count > 0 else { return false }
        toggle()
        return true
    }
}

/// A task at work: what it does now, with the steps so far behind it, and the dots. While it asks, the card has the word.
@MainActor
final class ChatTaskRow: ChatRow {
    let steps: ChatSteps
    private let dots: ChatWaitingRow
    override var accent: NSColor { didSet { dots.accent = accent } }

    init(zoom: CGFloat, accent: NSColor) {
        steps = ChatSteps(zoom: zoom)
        dots = ChatWaitingRow(accent: accent)
        super.init(accent: accent)
        steps.onToggle = { [weak self] by in
            guard let self else { return }
            grew(by, moving: [dots])
        }
        addSubview(steps)
        addSubview(dots)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ progress: AutopilotProgress, steps done: [AutopilotRun.Step]) {
        steps.show(progress.phase == .asking ? L10n.tr("Waiting for you") : progress.line, steps: done)
        dots.isHidden = progress.phase == .asking
        dots.line = progress.line
        needsLayout = true
    }

    override func height(width: CGFloat) -> CGFloat { steps.height(width: width) + (dots.isHidden ? 0 : dots.height(width: width)) }

    override func layout() {
        super.layout()
        let foot = steps.height(width: bounds.width)
        steps.frame = NSRect(x: 0, y: 0, width: bounds.width, height: foot)
        dots.frame = NSRect(x: 0, y: foot, width: bounds.width, height: ChatLook.dotsSize.height)
    }
}
