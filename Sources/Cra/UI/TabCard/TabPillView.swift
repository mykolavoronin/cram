import AppKit
import CraCore
import SwiftUI

/// The tab's pill (TabPill): the name given to it, if any, then its things' icons on small leaning cards that fan out under
/// the pointer. A click opens the tab's card.
@MainActor
final class TabPillView: NSView, PointerHovering {
    struct Model: Equatable {
        /// "" for a tab no one named: the pill shows the icons alone.
        var name: String
        /// What VoiceOver and the tooltip call it.
        var spoken: String
        var icons: [NSImage?]
        /// The icon picked for the tab stands in front of the name.
        var own: NSImage?
        var color: GroupColor?
    }

    var action: () -> Void = {}
    /// Off in a narrow bar, where the icons stand alone.
    var showsName = true { didSet { if showsName != oldValue { needsLayout = true } } }
    private let label = NSTextField.sidebarLabel(size: Design.TypeSize.tooltip, weight: .medium)
    private let ownIcon = NSImageView()
    /// The faint dark line just outside the pill's light edge.
    private let outline = CALayer()
    private var cards: [CALayer] = []
    private var model: Model?
    private var hover = NSColor.clear
    private(set) var pointerHovered = false
    private var tip: ArcTooltipAnchorView?

    private var hasName: Bool { showsName && model?.name.isEmpty == false }
    private var ownWidth: CGFloat { model?.own == nil ? 0 : TabPill.icon + TabPill.gap }
    private var nameWidth: CGFloat {
        hasName ? min(TabPill.nameWidth, ceil(label.attributedStringValue.size().width)) + TabPill.gap : 0
    }
    private var stackWidth: CGFloat { TabPill.stackWidth(cards.count) }
    var width: CGFloat { 2 * TabPill.side + ownWidth + nameWidth + stackWidth }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = TabPill.height / 2
        layer?.borderWidth = TabPill.edge
        outline.borderWidth = TabPill.line
        outline.borderColor = NSColor.black.withAlphaComponent(TabPill.lineAlpha).cgColor
        outline.cornerCurve = .continuous
        outline.cornerRadius = TabPill.height / 2 + TabPill.line
        layer?.addSublayer(outline)
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityElement(false)
        ownIcon.imageScaling = .scaleProportionallyDown
        ownIcon.setAccessibilityElement(false)
        addSubview(ownIcon)
        addSubview(label)
        tip = ArcTooltipAnchorView.attach(to: self, help: L10n.tr("What's in This Tab"))
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ m: Model, ink: NSColor, hover: NSColor) {
        self.hover = hover
        label.textColor = ink
        ownIcon.contentTintColor = ink
        // Light words mean a dark bar.
        let dark = (ink.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.5
        layer?.borderColor = NSColor.white.withAlphaComponent(TabPill.edgeAlpha(dark: dark)).cgColor
        if m != model {
            let grew = model != nil && m.icons.count > (model?.icons.count ?? 0)
            model = m
            label.stringValue = m.name
            ownIcon.image = m.own
            ownIcon.isHidden = m.own == nil
            build(m.icons, grew: grew)
            needsLayout = true
            superview?.needsLayout = true
        }
        refresh(fade: false)
    }

    private func build(_ icons: [NSImage?], grew: Bool) {
        cards.forEach { $0.removeFromSuperlayer() }
        cards = icons.map { icon in
            let card = CALayer(), picture = CALayer()
            card.bounds = CGRect(x: 0, y: 0, width: TabPill.card, height: TabPill.card)
            card.backgroundColor = .white
            card.cornerRadius = TabPill.cardRadius
            card.cornerCurve = .continuous
            card.borderWidth = 0.5
            card.borderColor = NSColor.black.withAlphaComponent(PanePicture.edge).cgColor
            card.allowsEdgeAntialiasing = true
            picture.frame = card.bounds.insetBy(dx: (TabPill.card - TabPill.icon) / 2, dy: (TabPill.card - TabPill.icon) / 2)
            picture.contentsGravity = .resizeAspect
            picture.contentsScale = 2
            picture.contents = icon?.layerContents(forContentsScale: 2)
            card.addSublayer(picture)
            return card
        }
        // The front card is the first: added last, it lies over the others.
        for card in cards.reversed() { layer?.addSublayer(card) }
        guard grew, let last = cards.last, !ReduceMotion.isOn else { return }
        let pop = CASpringAnimation(keyPath: "transform.scale", spring: Design.Motion.lively)
        pop.fromValue = 0.3
        pop.toValue = 1
        last.add(pop, forKey: "pop")
    }

    private func refresh(fade: Bool) {
        let rest = model?.color.map { NSColor(displayP3: $0.swatch(dark: false)).withAlphaComponent(pointerHovered ? 0.45 : 0.3) }
        SidebarHoverFade.fill((rest ?? (pointerHovered ? hover : .clear)).cgColor, on: layer, fade: fade ? .field : nil)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.frame = bounds.insetBy(dx: -TabPill.line, dy: -TabPill.line)
        CATransaction.commit()
        var x = TabPill.side
        ownIcon.frame = NSRect(x: x, y: (bounds.height - TabPill.icon) / 2, width: TabPill.icon, height: TabPill.icon)
        x += ownWidth
        label.isHidden = !hasName
        if hasName {
            let size = label.intrinsicContentSize
            label.frame = NSRect(x: x - SidebarText.inset, y: (bounds.height - size.height) / 2,
                                 width: nameWidth - TabPill.gap + 2 * SidebarText.inset, height: size.height)
        }
        fan(animated: false)
    }

    /// The cards in their places: close together and leaning at rest, side by side and level under the pointer.
    private func fan(animated: Bool) {
        let places = TabPill.places(cards.count, open: pointerHovered), left = TabPill.side + ownWidth + nameWidth
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, card) in cards.enumerated() {
            let to = CGPoint(x: left + places[index] + TabPill.card / 2, y: bounds.midY)
            let lean = pointerHovered ? 0 : TabPill.lean[index % TabPill.lean.count] * .pi / 180
            let turn = CATransform3DMakeRotation(lean, 0, 0, 1)
            if animated, !ReduceMotion.isOn {
                let shown = card.presentation() ?? card
                for (key, from, end) in [("position", NSValue(point: shown.position), NSValue(point: to)),
                                         ("transform", NSValue(caTransform3D: shown.transform), NSValue(caTransform3D: turn))] {
                    let move = CASpringAnimation(keyPath: key, spring: Design.Motion.quick)
                    move.fromValue = from
                    move.toValue = end
                    card.add(move, forKey: key)
                }
            }
            card.position = to
            card.transform = turn
        }
        CATransaction.commit()
    }

    // MARK: Pointer, keyboard, VoiceOver

    func pointerHoverChecked(_ inside: Bool) {
        guard inside != pointerHovered else { return }
        pointerHovered = inside
        refresh(fade: true)
        fan(animated: true)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }

    private func press(_ down: Bool) {
        guard let layer else { return }
        SidebarPressFill.scaleButton(layer, pressed: down, animated: !ReduceMotion.isOn)
    }
    override func mouseDown(with event: NSEvent) { press(true) }
    override func mouseUp(with event: NSEvent) {
        press(false)
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override var mouseDownCanMoveWindow: Bool { false }
    @objc(_opaqueRectForWindowMoveWhenInTitlebar)
    func titlebarDragExclusion() -> NSRect { bounds }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }

    override var acceptsFirstResponder: Bool {
        ToolbarKeyboard.takesFocus(enabled: true, byClick: NSApp.currentEvent?.isPointerPress == true)
    }
    override var canBecomeKeyView: Bool {
        ToolbarKeyboard.tabStops(fullKeyboardAccess: NSApp.isFullKeyboardAccessEnabled, enabled: true) && super.canBecomeKeyView
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(cgPath: Capsule().path(in: bounds).cgPath).fill() }
    override func keyDown(with event: NSEvent) {
        guard ToolbarKeyboard.presses(event) else { return super.keyDown(with: event) }
        action()
    }
    override func isAccessibilityElement() -> Bool { !isHidden }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { L10n.tr("What's in This Tab") }
    override func accessibilityValue() -> Any? { model?.spoken }
    override func accessibilityPerformPress() -> Bool {
        action()
        return true
    }
}
