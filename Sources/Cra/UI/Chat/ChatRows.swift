import AppKit
import SwiftUI

/// The chat's colours: its paper takes a little of the space's colour, the field and the capsule of dots stand out from it,
/// and the person's words have more of it.
@MainActor
enum ChatInk {
    private static func paper(_ share: CGFloat, _ colour: NSColor) -> NSColor {
        let paper = NSColor(hex: NoteEditorView.paper)
        return paper.blended(withFraction: share, of: colour) ?? paper
    }
    static func ground(_ accent: NSColor) -> NSColor { paper(ChatLook.groundTint, accent) }
    static func bubble(_ accent: NSColor) -> NSColor { paper(ChatLook.bubbleTint, accent) }
    static var raised: NSColor { NoteEditorView.dark ? paper(ChatLook.darkLift, .white) : paper(0, .white) }
    /// A dot at rest, and at the top of its hop.
    static func dots(_ accent: NSColor) -> (rest: NSColor, top: NSColor) {
        (accent, accent.blended(withFraction: ChatLook.dotShade, of: NoteEditorView.dark ? .white : .black) ?? accent)
    }
}

/// A row of the conversation: it says how tall it is for a width, and lays itself out in its frame.
@MainActor
class ChatRow: NSView {
    override var isFlipped: Bool { true }
    /// The space's colour.
    var accent: NSColor { didSet { if accent != oldValue { applyColors() } } }

    init(accent: NSColor = .controlAccentColor) {
        self.accent = accent
        super.init(frame: .zero)
        wantsLayer = true
        // A new row fades and moves past its own frame.
        layer?.masksToBounds = false
    }

    required init?(coder: NSCoder) { fatalError() }

    func height(width: CGFloat) -> CGFloat { 0 }
    func applyColors() {}

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    /// A new message comes up into its place.
    func arrive() {
        guard let layer else { return }
        Self.fade(layer, from: 0, to: 1)
        if !ReduceMotion.isOn { Self.slide(layer, y: down(ChatLook.rise), Design.Motion.settle) }
    }

    /// It is no longer part of the conversation.
    func leave() { removeFromSuperview() }

    /// The row grew by so much where it stands; what is under it makes room (ChatView).
    var onGrow: (CGFloat) -> Void = { _ in }

    /// Its steps opened or closed: `views` under them move with it.
    final func grew(_ by: CGFloat, moving views: [NSView]) {
        needsLayout = true
        onGrow(by)
        layoutSubtreeIfNeeded()
        guard !ReduceMotion.isOn else { return }
        for case let layer? in views.map(\.layer) { Self.slide(layer, y: down(-by), Design.Motion.settle) }
    }

    /// `points` further down the page, as the layers count it.
    final func down(_ points: CGFloat) -> CGFloat { superview?.isFlipped == false ? -points : points }

    static func fade(_ layer: CALayer, from: Float, to: Float) {
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue) = (from, to)
        fade.duration = Design.Motion.fade
        layer.add(fade, forKey: "fade")
    }

    /// From `x`, `y` off its place into it.
    static func slide(_ layer: CALayer, x: CGFloat = 0, y: CGFloat = 0, _ spring: Design.Spring) {
        for (axis, from) in [("x", x), ("y", y)] where from != 0 {
            let move = CASpringAnimation(keyPath: "transform.translation.\(axis)", spring: spring)
            (move.fromValue, move.toValue) = (from, 0)
            layer.add(move, forKey: "slide.\(axis)")
        }
    }
}

/// What the person asked, in a bubble at the right in the space's colour. Under the pointer: when, and Copy.
@MainActor
final class ChatQuestionRow: ChatRow, PointerHovering {
    private let bubble = NSView()
    private let text = ChatTextView.make()
    private let time = NSTextField(labelWithString: "")
    private let copy = ToolbarGlyphButton()
    private let words: String
    private var hovering = false { didSet { if hovering != oldValue { showMeta(animated: true) } } }

    init(_ question: Chat.Turn, zoom: CGFloat, accent: NSColor) {
        words = question.text
        super.init(accent: accent)
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = ChatLook.bubbleRadius
        bubble.layer?.cornerCurve = .continuous
        let style = NSMutableParagraphStyle()
        style.lineSpacing = ChatLook.lineSpacing
        text.show(NSAttributedString(string: words, attributes: [
            .font: NSFont.systemFont(ofSize: ChatLook.body * zoom), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]), flowing: false)
        time.stringValue = question.date.map { $0.formatted(date: .omitted, time: .shortened) } ?? ""
        time.font = .systemFont(ofSize: ChatLook.small)
        time.textColor = .tertiaryLabelColor
        copy.action = { [weak self] in
            guard let self else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(words, forType: .string)
            drawCopy("checkmark")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.drawCopy() }
        }
        [bubble, text, time, copy].forEach(addSubview)
        applyColors()
        showMeta(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func applyColors() {
        bubble.layer?.backgroundColor = ChatInk.bubble(accent).cgColor
        drawCopy()
    }

    private func drawCopy(_ symbol: String = "square.on.square") {
        let fill = Design.Ink.glyphHover(light: !NoteEditorView.dark)
        copy.configure(symbol: symbol, image: nil, help: L10n.tr("Copy"), enabled: true, width: ChatLook.actionSide, iconSize: Design.TypeSize.body,
                       tint: .tertiaryLabelColor, hover: NSColor(white: fill.white, alpha: fill.alpha), animated: true)
    }

    private func showMeta(animated: Bool) {
        for view in [time, copy] {
            guard animated else { view.alphaValue = hovering ? 1 : 0; continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Design.Motion.fade
                view.animator().alphaValue = hovering ? 1 : 0
            }
        }
    }

    // MARK: Sent

    /// It leaves the field, `start` in this row: as wide as the field at first and nearly the colour of the page.
    func send(from start: NSRect) {
        guard window != nil, !ReduceMotion.isOn, let layer, let shape = bubble.layer, let line = text.layer else { return arrive() }
        layoutSubtreeIfNeeded()
        Self.slide(layer, y: down(start.minY - bubble.frame.minY), ChatLook.send)
        Self.slide(line, x: start.minX + ChatLook.textInset - text.frame.minX, Design.Motion.quick)
        let anchor = shape.anchorPoint.x
        let place = CASpringAnimation(keyPath: "position.x", spring: Design.Motion.quick)
        (place.fromValue, place.toValue) = (start.minX + anchor * start.width, bubble.frame.minX + anchor * bubble.frame.width)
        let width = CASpringAnimation(keyPath: "bounds.size.width", spring: Design.Motion.quick)
        (width.fromValue, width.toValue) = (start.width, bubble.frame.width)
        let tint = CABasicAnimation(keyPath: "backgroundColor")
        (tint.fromValue, tint.toValue) = (ChatInk.raised.cgColor, ChatInk.bubble(accent).cgColor)
        tint.duration = ChatLook.sendTint
        shape.add(place, forKey: "send.place")
        shape.add(width, forKey: "send.width")
        shape.add(tint, forKey: "send.tint")
    }

    // MARK: Layout

    private func textWidth(_ width: CGFloat) -> CGFloat {
        let limit = max(40, width * ChatLook.bubbleShare - 2 * ChatLook.bubbleInset.width)
        return min(limit, text.naturalWidth(limit: limit))
    }

    override func height(width: CGFloat) -> CGFloat {
        text.wordsHeight(width: textWidth(width)) + 2 * ChatLook.bubbleInset.height + ChatLook.metaHeight
    }

    override func layout() {
        super.layout()
        let inset = ChatLook.bubbleInset, w = textWidth(bounds.width), foot = bounds.height - ChatLook.metaHeight
        bubble.frame = NSRect(x: bounds.width - w - 2 * inset.width, y: 0, width: w + 2 * inset.width, height: foot)
        text.frame = NSRect(x: bubble.frame.minX + inset.width, y: inset.height, width: w, height: foot - inset.height)
        let side = ChatLook.actionSide, line = NSSize(width: time.wholeWidth, height: time.intrinsicContentSize.height)
        copy.frame = NSRect(x: bounds.width - side, y: foot + (ChatLook.metaHeight - side) / 2, width: side, height: side)
        time.frame = NSRect(x: copy.frame.minX - line.width - 8, y: foot + (ChatLook.metaHeight - line.height) / 2, width: line.width, height: line.height)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) { hovering = inside }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }
}

/// An answer: how long it took, its text, and what can be done with it.
@MainActor
final class ChatAnswerRow: ChatRow {
    let text = ChatTextView.make()
    let worked: ChatSteps
    private let appsLine = ChatAppsLine()
    /// The connected apps read for it, named over the words.
    var apps: [ConnectedApp.ID] = [] { didSet { if apps != oldValue { appsLine.show(apps); needsLayout = true } } }
    private let actions = [ToolbarGlyphButton(), ToolbarGlyphButton(), ToolbarGlyphButton()]
    private var markdown = ""
    private var zoom: CGFloat
    var isNewest = false { didSet { if isNewest != oldValue { showActions(animated: false) } } }
    private var isWhole = false
    /// The words stood at the top while they were written; they make room for the line over them.
    private var makesRoom = false
    private var room: CGFloat = 0
    var onCopy: () -> Void = {}
    var onRetry: () -> Void = {}
    var onKeep: () -> Void = {}

    init(zoom: CGFloat) {
        self.zoom = zoom
        worked = ChatSteps(zoom: zoom)
        super.init()
        worked.isHidden = true
        worked.onToggle = { [weak self] by in
            guard let self else { return }
            grew(by, moving: [appsLine, text] + actions.map { $0 as NSView })
        }
        [worked, appsLine, text].forEach(addSubview)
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
        apps = turn.apps
        show(turn.text, flowing: !text.finished)
        text.finish()
        isWhole = true
        let was = top
        let line = turn.stopped ? L10n.tr("Stopped") : Chat.worked(turn.seconds)
        worked.show(line ?? (turn.steps.isEmpty ? "" : L10n.tr("Steps")), steps: turn.steps)
        worked.isHidden = line == nil && turn.steps.isEmpty
        room = top - was
        makesRoom = window != nil && room > 0
        showActions(animated: true)
        needsLayout = true
    }

    /// The line of how long it took with its steps, then the one of the apps, then the words.
    private func appsTop(_ width: CGFloat) -> CGFloat { worked.isHidden ? 0 : worked.height(width: width) }
    private func top(_ width: CGFloat) -> CGFloat { appsTop(width) + (apps.isEmpty ? 0 : ChatLook.workedHeight) }
    private var top: CGFloat { top(bounds.width) }

    override func height(width: CGFloat) -> CGFloat { top(width) + text.height(width: width) + ChatLook.actionsGap + ChatLook.actionSide }

    override func layout() {
        super.layout()
        let appsTop = appsTop(bounds.width)
        worked.frame = NSRect(x: 0, y: 0, width: bounds.width, height: appsTop)
        appsLine.frame = NSRect(x: 0, y: appsTop, width: bounds.width, height: TabPill.card)
        let side = ChatLook.actionSide, below = bounds.height - side
        text.frame = NSRect(x: 0, y: top, width: bounds.width, height: max(0, below - ChatLook.actionsGap - top))
        // The first glyph stands in line with the words, its shade a little out.
        for (n, button) in actions.enumerated() { button.frame = NSRect(x: CGFloat(n) * side - 3, y: below, width: side, height: side) }
        guard makesRoom else { return }
        makesRoom = false
        if let layer = worked.layer { Self.fade(layer, from: 0, to: 1) }
        guard !ReduceMotion.isOn else { return }
        for case let layer? in [text.layer, appsLine.layer] + actions.map(\.layer) { Self.slide(layer, y: down(-room), Design.Motion.settle) }
    }

    private func drawActions(copySymbol: String = "square.on.square") {
        let fill = Design.Ink.glyphHover(light: !NoteEditorView.dark)
        let looks = [(copySymbol, L10n.tr("Copy")), ("note.text.badge.plus", L10n.tr("Keep as Note")), ("arrow.clockwise", L10n.tr("Try Again"))]
        for (button, look) in zip(actions, looks) {
            button.configure(symbol: look.0, image: nil, help: look.1, enabled: true, width: ChatLook.actionSide, iconSize: Design.TypeSize.body,
                             tint: .tertiaryLabelColor, hover: NSColor(white: fill.white, alpha: fill.alpha), animated: look.0 != "arrow.clockwise")
        }
    }

    private func copied() {
        drawActions(copySymbol: "checkmark")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.drawActions() }
    }

    private func showActions(animated: Bool) {
        let alpha: CGFloat = isWhole ? 1 : 0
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

    override func applyColors() { drawActions() }
}

/// An answer is on its way: three dots in a small capsule that hop up one after another. What is happening is said to VoiceOver.
@MainActor
final class ChatWaitingRow: ChatRow {
    private let capsule = CALayer()
    private let dots = (0..<3).map { _ in CALayer() }
    private let appIcon = NSImageView(), appName = NSTextField(labelWithString: "")
    private var app: ConnectedApp.ID?
    var line = "" { didSet { if line != oldValue { setAccessibilityLabel(line) } } }

    override init(accent: NSColor) {
        super.init(accent: accent)
        let shadow = Design.Shadow.popover
        capsule.cornerRadius = ChatLook.dotsSize.height / 2
        capsule.cornerCurve = .continuous
        capsule.shadowColor = NSColor.black.cgColor
        capsule.shadowOpacity = Float(shadow.opacity) / 4
        capsule.shadowRadius = shadow.radius
        capsule.shadowOffset = CGSize(width: 0, height: down(-shadow.y / 2))
        layer?.addSublayer(capsule)
        for dot in dots {
            dot.cornerRadius = ChatLook.dot / 2
            capsule.addSublayer(dot)
        }
        appName.font = .systemFont(ofSize: ChatLook.body)
        appName.textColor = .secondaryLabelColor
        for view in [appIcon, appName] {
            view.wantsLayer = true
            view.isHidden = true
            addSubview(view)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func applyColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        capsule.backgroundColor = ChatInk.raised.cgColor
        for dot in dots { dot.backgroundColor = ChatInk.dots(accent).rest.cgColor }
        CATransaction.commit()
        hop()
    }

    /// The connected app being read, beside the dots: its site can take a while.
    func show(app: ConnectedApp.ID?) {
        guard app != self.app else { return }
        self.app = app
        for view in [appIcon, appName] { view.isHidden = app == nil }
        guard let app else { return }
        appIcon.image = ConnectIcons.card(app, side: TabPill.card)
        line = ConnectPage.reading(app)
        appName.stringValue = line
        needsLayout = true
        for case let layer? in [appIcon.layer, appName.layer] {
            Self.fade(layer, from: 0, to: 1)
            if !ReduceMotion.isOn { Self.slide(layer, x: -ChatLook.dotsSink, Design.Motion.settle) }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        hop()
    }

    private func hop() {
        let ink = ChatInk.dots(accent), start = CACurrentMediaTime()
        for (n, dot) in dots.enumerated() {
            dot.removeAnimation(forKey: "hop")
            guard window != nil else { continue }
            let rest = ink.rest.cgColor, top = ink.top.cgColor
            let shade = CAKeyframeAnimation(keyPath: "backgroundColor")
            shade.values = [rest, top, top, rest, rest]
            let up = down(-ChatLook.dotLift)
            let lift = CAKeyframeAnimation(keyPath: "transform.translation.y")
            lift.values = [0, up, up, 0, 0]
            // With Reduce Motion they change their colour in place.
            let beat = CAAnimationGroup()
            beat.animations = ReduceMotion.isOn ? [shade] : [shade, lift]
            for part in [shade, lift] {
                part.keyTimes = ChatLook.dotTimes.map { NSNumber(value: $0) }
                part.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: ChatLook.dotTimes.count - 1)
            }
            beat.duration = ChatLook.dotBeat
            beat.beginTime = start + Double(n) * ChatLook.dotDelay
            beat.repeatCount = .infinity
            dot.add(beat, forKey: "hop")
        }
    }

    /// It sinks a little and fades where the first words come in.
    override func leave() {
        guard window != nil, let layer else { return removeFromSuperview() }
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in self?.removeFromSuperview() }
        Self.fade(layer, from: 1, to: 0)
        if !ReduceMotion.isOn {
            let sink = CABasicAnimation(keyPath: "transform.translation.y")
            (sink.fromValue, sink.toValue) = (0, down(ChatLook.dotsSink))
            sink.duration = Design.Motion.fade
            layer.add(sink, forKey: "sink")
        }
        CATransaction.commit()
        layer.opacity = 0
    }

    override func height(width: CGFloat) -> CGFloat { ChatLook.dotsSize.height }

    override func layout() {
        super.layout()
        let size = ChatLook.dotsSize, side = ChatLook.dot, step = side + ChatLook.dotGap
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        capsule.frame = NSRect(origin: .zero, size: size)
        for (n, dot) in dots.enumerated() {
            dot.frame = NSRect(x: (size.width - 3 * side - 2 * ChatLook.dotGap) / 2 + CGFloat(n) * step, y: (size.height - side) / 2, width: side, height: side)
        }
        CATransaction.commit()
        let card = TabPill.card, height = appName.intrinsicContentSize.height
        appIcon.frame = NSRect(x: size.width + ConnectPage.rowInset, y: (size.height - card) / 2, width: card, height: card)
        let x = appIcon.frame.maxX + ChatLook.pillGap
        appName.frame = NSRect(x: x, y: (size.height - height) / 2, width: max(0, bounds.width - x), height: height)
    }
}

/// The connected apps an answer was read from: their icons on cards, and their names.
@MainActor
final class ChatAppsLine: NSView {
    private let icons = NSImageView(), names = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        icons.imageScaling = .scaleNone
        icons.imageAlignment = .alignLeft
        icons.setAccessibilityElement(false)
        names.font = .systemFont(ofSize: ChatLook.body, weight: .medium)
        names.textColor = .secondaryLabelColor
        names.lineBreakMode = .byTruncatingTail
        isHidden = true
        [icons, names].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ apps: [ConnectedApp.ID]) {
        isHidden = apps.isEmpty
        names.stringValue = ConnectPage.used(apps) ?? ""
        icons.image = apps.isEmpty ? nil : ChatPageChip.stack(apps.map(ConnectIcons.icon))
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = icons.image?.size.width ?? 0, height = names.intrinsicContentSize.height, x = width + ChatLook.pillGap
        icons.frame = NSRect(x: 0, y: 0, width: width, height: bounds.height)
        names.frame = NSRect(x: x, y: (bounds.height - height) / 2, width: max(0, bounds.width - x), height: height)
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

    var width: CGFloat { label.wholeWidth - 2 * SidebarText.inset + ChatLook.pillHeight }

    private func fill(animated: Bool) {
        let light = !NoteEditorView.dark, hover = Design.Ink.rowHover(light: light), line = Design.Ink.separator(light: light)
        SidebarHoverFade.fill(NSColor(white: hover.white, alpha: hovering ? hover.alpha : 0).cgColor, on: layer, fade: animated ? .field : nil)
        layer?.borderColor = NSColor(white: line.white, alpha: line.alpha).cgColor
        label.textColor = hovering ? .labelColor : .secondaryLabelColor
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        let side = ChatLook.pillHeight / 2 - SidebarText.inset
        label.frame = NSRect(x: side, y: (bounds.height - height) / 2, width: max(0, bounds.width - 2 * side), height: height)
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
