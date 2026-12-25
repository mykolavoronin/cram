import AppKit

/// The key at the end of a page's sign-in field (SignInField says where): a click opens macOS's Passwords panel. It lies
/// in Chromium's page view, so it leaves with the page, and never takes the keys, as macOS fills the field that has them.
@MainActor
final class PasswordsKeyView: NSView {
    private let run: () -> Void
    private let glyph = NSImageView()
    private var hovered = false { didSet { paint() } }
    private var pressed = false { didSet { paint() } }

    init(run: @escaping () -> Void) {
        self.run = run
        super.init(frame: NSRect(x: 0, y: 0, width: ApplePasswords.keySide, height: ApplePasswords.keySide))
        // One look on every site: a page's field is light or dark whatever Cra is, so the key brings a light tile along.
        appearance = NSAppearance(named: .aqua)
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.glyphButton
        layer?.cornerCurve = .continuous
        glyph.image = NSImage(systemSymbolName: "key.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: ApplePasswords.glyphSize, weight: .medium))
        glyph.imageAlignment = .alignCenter
        glyph.frame = bounds
        glyph.autoresizingMask = [.width, .height]
        addSubview(glyph)
        let help = L10n.tr("Fill from Apple Passwords…")
        _ = ArcTooltipAnchorView.attach(to: self, help: help)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(help)
        paint()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func paint() {
        let tile = pressed ? NSColor.lightGray : hovered ? NSColor.white : NSColor.windowBackgroundColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.backgroundColor = tile.cgColor
            CATransaction.commit()
        }
        glyph.contentTintColor = hovered ? .labelColor : .secondaryLabelColor
    }

    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseDragged(with event: NSEvent) { pressed = bounds.contains(convert(event.locationInWindow, from: nil)) }
    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        run()
    }
    override func accessibilityPerformPress() -> Bool { run(); return true }
}
