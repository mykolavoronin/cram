import AppKit
import SwiftUI

/// A card that asks before something is done, in the field's place at a page's foot, after Dia's "Open this tab?": what it is
/// about, the thing itself in a box, and the answers under it.
@MainActor
final class AutopilotAskCard: NSView {
    struct Content {
        var symbol: String
        var title: String
        var detail: String
        /// The address, or the task in full.
        var box: String
        /// The third answer, at the left.
        var other: (title: String, act: () -> Void)?
        var no: (title: String, act: () -> Void)
        var yes: (title: String, act: () -> Void)
    }

    private let icon = NSImageView(), iconBack = NSView()
    private let title = NSTextField(labelWithString: ""), detail = NSTextField(wrappingLabelWithString: "")
    private let box = NSView(), boxText = NSTextField(wrappingLabelWithString: "")
    private let other: AutopilotCardButton?, no: AutopilotCardButton, yes: AutopilotCardButton

    init(_ content: Content, accent: NSColor) {
        other = content.other.map { AutopilotCardButton($0.title, accent: nil, action: $0.act) }
        no = AutopilotCardButton(content.no.title, accent: nil, action: content.no.act)
        yes = AutopilotCardButton(content.yes.title, accent: accent, action: content.yes.act)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = ChatLook.fieldRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        icon.image = SidebarSymbols.image(content.symbol, size: Design.TypeSize.rowTitle)
        icon.imageScaling = .scaleNone
        icon.contentTintColor = .labelColor
        for back in [iconBack, box] {
            back.wantsLayer = true
            back.layer?.cornerRadius = Design.Radius.dialogButton
            back.layer?.cornerCurve = .continuous
        }
        title.stringValue = content.title
        title.font = .systemFont(ofSize: Design.TypeSize.rowTitle, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        detail.stringValue = content.detail
        detail.font = .systemFont(ofSize: ChatLook.small)
        detail.textColor = .secondaryLabelColor
        detail.isSelectable = false
        boxText.stringValue = content.box
        boxText.font = .systemFont(ofSize: ChatLook.small)
        boxText.maximumNumberOfLines = AutopilotStartLook.boxLines
        boxText.cell?.truncatesLastVisibleLine = true
        boxText.isSelectable = false
        ([iconBack, icon, title, detail, box, boxText, other, no, yes] as [NSView?]).compactMap { $0 }.forEach(addSubview)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// Esc is no. Return allows nothing: a card can come up while the person types.
    override func cancelOperation(_ sender: Any?) { no.press() }
    override var acceptsFirstResponder: Bool { true }
    /// For scenarios.
    func press(yes: Bool) { yes ? self.yes.press() : no.press() }

    private func applyColors() {
        let light = !NoteEditorView.dark, line = Design.Ink.separator(light: light), fill = Design.Ink.rowHover(light: light)
        layer?.backgroundColor = NSColor(hex: NoteEditorView.paper).cgColor
        layer?.borderColor = NSColor(white: line.white, alpha: line.alpha).cgColor
        let shadow = Design.Shadow.popover
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = Float(shadow.opacity) / 3
        layer?.shadowRadius = shadow.radius
        layer?.shadowOffset = CGSize(width: 0, height: shadow.y)
        for back in [iconBack, box] { back.layer?.backgroundColor = NSColor(white: fill.white, alpha: fill.alpha).cgColor }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private struct Parts { var title, detail, box, boxText: NSRect; var foot: CGFloat }

    private func parts(width: CGFloat) -> Parts {
        let look = AutopilotStartLook.self, inset = look.cardInset
        let x = inset + look.icon + look.iconGap, text = max(40, width - x - inset)
        func height(_ field: NSTextField, _ width: CGFloat) -> CGFloat {
            field.stringValue.isEmpty ? 0 : ceil(field.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height)
        }
        let titleFrame = NSRect(x: x, y: inset, width: text, height: ceil(title.intrinsicContentSize.height))
        let detailFrame = NSRect(x: x, y: titleFrame.maxY + look.line, width: text, height: height(detail, text))
        let boxWidth = max(40, width - 2 * inset), inner = max(20, boxWidth - 2 * look.box)
        let boxTextHeight = height(boxText, inner)
        let boxFrame = NSRect(x: inset, y: max(detailFrame.maxY, inset + look.icon) + look.rowGap, width: boxWidth, height: boxTextHeight + 2 * look.box)
        return Parts(title: titleFrame, detail: detailFrame, box: boxFrame, boxText: boxFrame.insetBy(dx: look.box, dy: look.box), foot: boxFrame.maxY + look.rowGap)
    }

    func height(width: CGFloat) -> CGFloat { parts(width: width).foot + AutopilotStartLook.buttonHeight + AutopilotStartLook.cardInset }

    override func layout() {
        super.layout()
        let look = AutopilotStartLook.self, at = parts(width: bounds.width)
        iconBack.frame = NSRect(x: look.cardInset, y: look.cardInset, width: look.icon, height: look.icon)
        icon.frame = iconBack.frame
        (title.frame, detail.frame, box.frame, boxText.frame) = (at.title, at.detail, at.box, at.boxText)
        var right = bounds.width - look.cardInset
        for button in [yes, no] {
            button.frame = NSRect(x: right - button.width, y: at.foot, width: button.width, height: look.buttonHeight)
            right = button.frame.minX - look.buttonGap
        }
        if let other { other.frame = NSRect(x: look.cardInset, y: at.foot, width: min(other.width, max(0, right - look.cardInset)), height: look.buttonHeight) }
    }

    /// It comes up into its place.
    func arrive() {
        guard let layer else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = Design.Motion.fade
        layer.add(fade, forKey: "arrive.fade")
        guard !ReduceMotion.isOn else { return }
        let rise = CASpringAnimation(keyPath: "transform.translation.y", spring: Design.Motion.settle)
        rise.fromValue = ChatLook.rise
        rise.toValue = 0
        layer.add(rise, forKey: "arrive.rise")
    }
}

/// An answer on the card: in the space's colour for yes, on a light ground otherwise.
@MainActor
final class AutopilotCardButton: NSView, PointerHovering {
    private let label = NSTextField(labelWithString: "")
    private let accent: NSColor?
    private let action: () -> Void
    private var hovering = false { didSet { if hovering != oldValue { fill(animated: true) } } }

    /// `accent` nil: a quiet one.
    init(_ title: String, accent: NSColor?, action: @escaping () -> Void) {
        (self.accent, self.action) = (accent, action)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.dialogButton
        layer?.cornerCurve = .continuous
        label.stringValue = title
        label.font = .systemFont(ofSize: Design.TypeSize.body, weight: .medium)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityElement(false)
        addSubview(label)
        fill(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    var width: CGFloat { ceil(label.intrinsicContentSize.width) + AutopilotStartLook.buttonHeight }

    func press() { action() }

    private func fill(animated: Bool) {
        let light = !NoteEditorView.dark
        let rest = Design.Ink.rowHover(light: light), over = Design.Ink.glyphHover(light: light)
        let quiet = hovering ? over : rest
        let ground = accent.map { hovering ? $0.blended(withFraction: CGFloat(over.alpha), of: light ? .black : .white) ?? $0 : $0 }
        SidebarHoverFade.fill((ground ?? NSColor(white: quiet.white, alpha: quiet.alpha)).cgColor, on: layer, fade: animated ? .field : nil)
        let pale = accent.map { (HexColor.luminance(Color(nsColor: $0).hexString) ?? 0) > 0.6 }
        label.textColor = pale.map { $0 ? .black : .white } ?? .labelColor
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height, inset = AutopilotStartLook.buttonHeight / 4
        label.frame = NSRect(x: inset, y: (bounds.height - height) / 2, width: max(0, bounds.width - 2 * inset), height: height)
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
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { press() }
    }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label.stringValue }
    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }
}
