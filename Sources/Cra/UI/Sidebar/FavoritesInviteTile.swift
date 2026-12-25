import AppKit
import CraCore

/// The dashed place that asks for one more favorite (FavoritesInvite): Dia's outlined pin with a plus, whose line darkens
/// under the pointer, and after a moment a card beside the sidebar says what goes there. A click adds the open tab.
final class FavoritesInviteTile: NSView {
    var onPress: () -> Void = {}
    var onDismiss: () -> Void = {}
    var palette: SpacePalette? { didSet { if palette != oldValue { refresh() } } }
    private let line = CAShapeLayer()
    private let pin = NSImageView()
    private let plus = NSImageView()
    private var hovered = false { didSet { if hovered != oldValue { refresh() } } }
    private var card: FavoritesInviteCard?
    private var showWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        line.fillColor = nil
        line.lineWidth = 1
        line.lineDashPattern = [3, 3]
        line.actions = ["path": NSNull(), "strokeColor": NSNull()]
        layer?.addSublayer(line)
        pin.image = SidebarSymbols.image("pin", size: 13, weight: .regular)
        plus.image = SidebarSymbols.image("plus", size: 7, weight: .semibold)
        for v in [pin, plus] {
            v.imageScaling = .scaleNone
            addSubview(v)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(L10n.tr("Add to Favorites"))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func refresh() {
        guard let p = palette else { return }
        let colors = SidebarColors(p)
        // Dia's line at rest is as faint as the tiles beside it, and dark enough to read under the pointer.
        line.strokeColor = (hovered ? colors.textSecondary : colors.separator).cgColor
        for v in [pin, plus] { v.contentTintColor = hovered ? colors.textSecondary : colors.textTertiary }
    }

    override func layout() {
        super.layout()
        line.frame = bounds
        line.path = FavoriteTileMetrics.outline(in: bounds, inset: 0.5)
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        // The plus stands at the pin's upper right; the two are centred together.
        pin.frame = NSRect(x: c.x - 11, y: c.y - 8, width: 18, height: 18)
        plus.frame = NSRect(x: c.x + 3, y: c.y - 10, width: 9, height: 9)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { closeCard(animated: false) }
    }

    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
        closeCard(animated: false)
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        closeWork?.cancel()
        guard card == nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.showCard() }
        showWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + TabHoverCardMotion.showDelay, execute: work)
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        scheduleClose()
    }

    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        closeCard(animated: false)
        onPress()
    }
    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }

    private func scheduleClose() {
        showWork?.cancel()
        closeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.closeCard(animated: true) }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + TabHoverCardMotion.closeDelay, execute: work)
    }

    private func showCard() {
        guard hovered, card == nil, let window, window.isVisible, window.takesHoverPanels else { return }
        let side = window.sidebarSide
        let c = FavoritesInviteCard(dark: SystemAppearance.shared.isDark, growsFromRight: side == .right,
                                    onEnter: { [weak self] in self?.closeWork?.cancel() }, onExit: { [weak self] in self?.scheduleClose() },
                                    dismiss: { [weak self] in
                                        self?.closeCard(animated: true)
                                        self?.onDismiss()
                                    })
        let tile = window.convertToScreen(convert(bounds, to: nil))
        // Beside the sidebar, level with the tile, kept in the window, as a row's card is.
        let sidebar = superview.map { window.convertToScreen($0.convert($0.bounds, to: nil)) } ?? tile
        let bounds = window.parent?.frame ?? window.frame
        let top = TabHoverCard.cardTop(wanted: tile.midY + c.cardFrame.height / 2, height: c.cardFrame.height, windowMinY: bounds.minY, windowMaxY: bounds.maxY,
                                       inset: FolderPreviewMetrics.windowInset)
        c.place(cardTopLeft: NSPoint(x: side.cardMinX(beside: sidebar, gap: FolderPreviewMetrics.gapFromSidebar, width: c.cardFrame.width), y: top))
        window.addChildWindow(c, ordered: .above)
        c.open()
        card = c
    }

    private func closeCard(animated: Bool) {
        showWork?.cancel()
        closeWork?.cancel()
        card?.close(animated: animated)
        card = nil
    }
}

/// "Pin your favorite sites", what to do, and Dismiss, in a row card's colours.
private final class FavoritesInviteCard: HoverCardPanel {
    private static let inset: CGFloat = 12
    private static let width: CGFloat = 188

    init(dark: Bool, growsFromRight: Bool, onEnter: @escaping () -> Void, onExit: @escaping () -> Void, dismiss: @escaping () -> Void) {
        super.init(anchor: CGPoint(x: growsFromRight ? 1 : 0, y: 0.5),
                   opening: (TabHoverCardMotion.openScale, TabHoverCardMotion.openDuration),
                   closing: (TabHoverCardMotion.closeScale, TabHoverCardMotion.closeDuration), onEnter: onEnter, onExit: onExit)
        let tones = TabHoverCardTones(dark: dark)
        let title = NSTextField(wrappingLabelWithString: L10n.tr("Pin your favorite sites"))
        title.font = .systemFont(ofSize: TabHoverCardMetrics.titleSize, weight: .semibold)
        title.textColor = Self.color(tones.title)
        let text = NSTextField(wrappingLabelWithString: L10n.tr("Drag a tab here, or click to add the open one."))
        text.font = .systemFont(ofSize: TabHoverCardMetrics.siteSize)
        text.textColor = Self.color(tones.site)
        let button = FavoritesInviteDismiss(ink: Self.color(tones.title), fill: Self.color(tones.buttonHover), press: dismiss)
        let w = Self.width - 2 * Self.inset
        func height(_ l: NSTextField) -> CGFloat {
            l.isSelectable = false
            return ceil(l.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: w + 4, height: .greatestFiniteMagnitude)).height ?? 0)
        }
        let titleHeight = height(title), textHeight = height(text), buttonHeight: CGFloat = 28
        let h = Self.inset + titleHeight + 2 + textHeight + 10 + buttonHeight + 6
        setCardSize(NSSize(width: Self.width, height: h))
        // A label draws its text 2 pt in from its frame.
        title.frame = NSRect(x: Self.inset - 2, y: h - Self.inset - titleHeight, width: w + 4, height: titleHeight)
        text.frame = NSRect(x: Self.inset - 2, y: title.frame.minY - 2 - textHeight, width: w + 4, height: textHeight)
        button.frame = NSRect(x: 6, y: 6, width: Self.width - 12, height: buttonHeight)
        for v in [title, text, button] { card.addSubview(v) }
        guard let layer = card.layer else { return }
        layer.cornerRadius = TabHoverCardMetrics.corner
        layer.cornerCurve = .continuous
        layer.backgroundColor = Self.color(tones.fill).cgColor
        layer.borderWidth = TabHoverCardMetrics.ring
        layer.borderColor = Self.color(tones.ring).cgColor
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = Float(tones.shadow)
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: -4)
        layer.shadowPath = NSBezierPath(continuousRect: card.bounds, radius: TabHoverCardMetrics.corner).cgPath
    }

    private static func color(_ i: TabHoverCardTones.Ink) -> NSColor {
        NSColor(srgbRed: i.rgb.r, green: i.rgb.g, blue: i.rgb.b, alpha: i.alpha)
    }
}

/// The card's one button, filled at rest as Dia's.
private final class FavoritesInviteDismiss: NSView {
    private let press: () -> Void
    private let label = NSTextField(labelWithString: L10n.tr("Dismiss"))

    init(ink: NSColor, fill: NSColor, press: @escaping () -> Void) {
        self.press = press
        super.init(frame: .zero)
        wantsLayer = true
        // Concentric with the card, 6 pt in.
        layer?.cornerRadius = TabHoverCardMetrics.corner - 6
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = fill.cgColor
        label.font = .systemFont(ofSize: TabHoverCardMetrics.siteSize)
        label.textColor = ink
        label.alignment = .center
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(label.stringValue)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func layout() {
        super.layout()
        let h = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
    }
    override func mouseDown(with event: NSEvent) { alphaValue = 0.7 }
    override func mouseUp(with event: NSEvent) {
        alphaValue = 1
        if bounds.contains(convert(event.locationInWindow, from: nil)) { press() }
    }
    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }
}
