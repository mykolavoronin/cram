import AppKit

/// A row of the conversation: it says how tall it is for a width, and lays itself out in its frame.
@MainActor
class ChatRow: NSView {
    override var isFlipped: Bool { true }
    func height(width: CGFloat) -> CGFloat { 0 }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        // A new row fades and rises past its own frame.
        layer?.masksToBounds = false
    }

    required init?(coder: NSCoder) { fatalError() }

    /// A new message comes up into its place.
    func arrive() {
        guard let layer else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = Design.Motion.fade
        layer.add(fade, forKey: "arrive.fade")
        guard !ReduceMotion.isOn else { return }
        let rise = CASpringAnimation(keyPath: "transform.translation.y", spring: Design.Motion.settle)
        rise.fromValue = layer.isGeometryFlipped || superview?.isFlipped == true ? ChatLook.rise : -ChatLook.rise
        rise.toValue = 0
        layer.add(rise, forKey: "arrive.rise")
    }
}

/// What the person asked, in a bubble at the right.
@MainActor
final class ChatQuestionRow: ChatRow {
    private let bubble = NSView()
    private let text = ChatTextView.make()

    init(_ question: String, zoom: CGFloat) {
        super.init()
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = ChatLook.bubbleRadius
        bubble.layer?.cornerCurve = .continuous
        addSubview(bubble)
        addSubview(text)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = ChatLook.lineSpacing
        text.show(NSAttributedString(string: question, attributes: [
            .font: NSFont.systemFont(ofSize: ChatLook.body * zoom), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]), flowing: false)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func applyColors() {
        let fill = Design.Ink.rowHover(light: !NoteEditorView.dark)
        bubble.layer?.backgroundColor = NSColor(white: fill.white, alpha: fill.alpha).cgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func textWidth(_ width: CGFloat) -> CGFloat {
        let limit = max(40, width * ChatLook.bubbleShare - 2 * ChatLook.bubbleInset.width)
        return min(limit, text.naturalWidth(limit: limit))
    }

    override func height(width: CGFloat) -> CGFloat { text.height(width: textWidth(width)) + 2 * ChatLook.bubbleInset.height }

    override func layout() {
        super.layout()
        let inset = ChatLook.bubbleInset, w = textWidth(bounds.width)
        bubble.frame = NSRect(x: bounds.width - w - 2 * inset.width, y: 0, width: w + 2 * inset.width, height: bounds.height)
        text.frame = NSRect(x: bubble.frame.minX + inset.width, y: inset.height, width: w, height: bounds.height - 2 * inset.height)
    }
}

/// An answer: how long it took, its text, and what can be done with it, which shows under the pointer and on the newest one.
@MainActor
final class ChatAnswerRow: ChatRow {
    let text = ChatTextView.make()
    private let worked = NSTextField(labelWithString: "")
    private let actions = [ToolbarGlyphButton(), ToolbarGlyphButton(), ToolbarGlyphButton()]
    private var markdown = ""
    private var zoom: CGFloat
    private var hovering = false { didSet { if hovering != oldValue { showActions(animated: true) } } }
    var isNewest = false { didSet { if isNewest != oldValue { showActions(animated: false) } } }
    private var isWhole = false
    var onCopy: () -> Void = {}
    var onRetry: () -> Void = {}
    var onKeep: () -> Void = {}

    init(zoom: CGFloat) {
        self.zoom = zoom
        super.init()
        worked.textColor = .tertiaryLabelColor
        worked.font = .systemFont(ofSize: ChatLook.small)
        worked.isHidden = true
        addSubview(worked)
        addSubview(text)
        actions.forEach(addSubview)
        actions[0].action = { [weak self] in
            self?.onCopy()
            self?.copied()
        }
        actions[1].action = { [weak self] in self?.onKeep() }
        actions[2].action = { [weak self] in self?.onRetry() }
        drawActions()
        showActions(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The answer so far, or all of it; `flowing` while it is being written.
    func show(_ markdown: String, flowing: Bool) {
        guard markdown != self.markdown else { return }
        self.markdown = markdown
        text.show(ChatText.render(markdown, scale: zoom), flowing: flowing)
    }

    func finish(_ turn: Chat.Turn) {
        show(turn.text, flowing: !text.finished)
        text.finish()
        isWhole = true
        let line = turn.stopped ? L10n.tr("Stopped") : Chat.worked(turn.seconds)
        worked.stringValue = line ?? ""
        worked.isHidden = line == nil
        showActions(animated: true)
        needsLayout = true
    }

    private var top: CGFloat { worked.isHidden ? 0 : ChatLook.workedHeight }

    override func height(width: CGFloat) -> CGFloat { top + text.height(width: width) + ChatLook.actionsHeight + 4 }

    override func layout() {
        super.layout()
        worked.frame = NSRect(x: 0, y: 0, width: bounds.width, height: ChatLook.workedHeight)
        let below = bounds.height - ChatLook.actionsHeight
        text.frame = NSRect(x: 0, y: top, width: bounds.width, height: max(0, below - 4 - top))
        for (n, button) in actions.enumerated() {
            button.frame = NSRect(x: CGFloat(n) * (ChatLook.actionsHeight + 2) - 6, y: below, width: ChatLook.actionsHeight, height: ChatLook.actionsHeight - 2)
        }
    }

    private func drawActions(copySymbol: String = "square.on.square") {
        let fill = Design.Ink.glyphHover(light: !NoteEditorView.dark)
        let looks = [(copySymbol, L10n.tr("Copy")), ("note.text.badge.plus", L10n.tr("Keep as Note")), ("arrow.clockwise", L10n.tr("Try Again"))]
        for (button, look) in zip(actions, looks) {
            button.configure(symbol: look.0, image: nil, help: look.1, enabled: true, width: ChatLook.actionsHeight, iconSize: Design.TypeSize.tooltip,
                             tint: .secondaryLabelColor, hover: NSColor(white: fill.white, alpha: fill.alpha), animated: look.0 != "arrow.clockwise")
        }
    }

    private func copied() {
        drawActions(copySymbol: "checkmark")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.drawActions() }
    }

    private func showActions(animated: Bool) {
        let alpha: CGFloat = isWhole && (hovering || isNewest) ? 1 : 0
        for (n, button) in actions.enumerated() {
            // Only the newest answer can be tried again.
            button.isHidden = !isWhole || n == 2 && !isNewest
            guard button.alphaValue != alpha else { continue }
            guard animated else { button.alphaValue = alpha; continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Design.Motion.fade
                button.animator().alphaValue = alpha
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        drawActions()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }
}

extension ChatAnswerRow: PointerHovering {
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) { hovering = inside }
}

/// An answer is on its way: three dots that breathe, and what is happening.
@MainActor
final class ChatWaitingRow: ChatRow {
    private let dots = (0..<3).map { _ in CALayer() }
    private let label = NSTextField(labelWithString: "")
    var line = "" { didSet { label.stringValue = line } }

    override init() {
        super.init()
        for dot in dots {
            dot.cornerRadius = ChatLook.dot / 2
            layer?.addSublayer(dot)
        }
        label.font = .systemFont(ofSize: ChatLook.small)
        label.textColor = .tertiaryLabelColor
        addSubview(label)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func applyColors() {
        let ink = NSColor(white: NoteEditorView.dark ? 1 : 0, alpha: CGFloat(Design.Ink.text(.secondary, light: !NoteEditorView.dark).alpha)).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for dot in dots { dot.backgroundColor = ink }
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for (n, dot) in dots.enumerated() {
            dot.removeAllAnimations()
            guard window != nil, !ReduceMotion.isOn else { continue }
            let beat = CAKeyframeAnimation(keyPath: "opacity")
            beat.values = [ChatLook.dotLow, 1, ChatLook.dotLow, ChatLook.dotLow]
            beat.keyTimes = [0, 0.25, 0.55, 1]
            beat.duration = ChatLook.dotBeat
            beat.beginTime = CACurrentMediaTime() + Double(n) * ChatLook.dotBeat / 7
            beat.fillMode = .backwards
            beat.repeatCount = .infinity
            dot.add(beat, forKey: "beat")
        }
    }

    override func height(width: CGFloat) -> CGFloat { ChatLook.workedHeight }

    override func layout() {
        super.layout()
        let side = ChatLook.dot
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (n, dot) in dots.enumerated() {
            dot.frame = NSRect(x: CGFloat(n) * (side + ChatLook.dotGap), y: (bounds.height - side) / 2, width: side, height: side)
        }
        CATransaction.commit()
        let x = 3 * (side + ChatLook.dotGap) + 6
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: x, y: (bounds.height - height) / 2, width: max(0, bounds.width - x), height: height)
    }
}

/// A button with words in it: a suggestion, a tool to pick, Try Again.
@MainActor
final class ChatPill: NSView, PointerHovering {
    private let label = NSTextField(labelWithString: "")
    private let action: () -> Void
    private var hovering = false { didSet { if hovering != oldValue { fill(animated: true) } } }
    let title: String

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = ChatLook.pillHeight / 2
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        label.stringValue = title
        label.font = .systemFont(ofSize: Design.TypeSize.body)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        fill(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    var width: CGFloat { ceil(label.intrinsicContentSize.width) + ChatLook.pillHeight }

    private func fill(animated: Bool) {
        let light = !NoteEditorView.dark, hover = Design.Ink.rowHover(light: light), line = Design.Ink.separator(light: light)
        SidebarHoverFade.fill(NSColor(white: hover.white, alpha: hovering ? hover.alpha : 0).cgColor, on: layer, fade: animated ? .field : nil)
        layer?.borderColor = NSColor(white: line.white, alpha: line.alpha).cgColor
        label.textColor = hovering ? .labelColor : .secondaryLabelColor
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: ChatLook.pillHeight / 2, y: (bounds.height - height) / 2, width: max(0, bounds.width - ChatLook.pillHeight), height: height)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        fill(animated: false)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) { hovering = inside }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { action() } }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { title }
    override func accessibilityPerformPress() -> Bool {
        action()
        return true
    }
}
