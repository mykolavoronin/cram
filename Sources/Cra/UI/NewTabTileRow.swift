import AppKit

/// What a new tab can be besides a page (CraCore NewTabTiles): Add's drawn tiles in a row, under the home page's box or
/// at the foot of ⌘T's bar.
@MainActor
final class NewTabTileRow: NSView {
    var onPick: (AddPaneMenu.Item) -> Void = { _ in }
    /// False while the page's search lists rows over them.
    var clickable = true
    private let rule = NSView()
    private var tiles: [NewTabTile] = []
    private var shown: (rows: [AddPaneMenu.Row], accent: String) = ([], "")

    init() {
        super.init(frame: .zero)
        rule.wantsLayer = true
        addSubview(rule)
        setAccessibilityRole(.group)
        setAccessibilityLabel(L10n.tr("New Tab"))
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? { clickable ? super.hitTest(point) : nil }

    /// `line`: the bar's divider, as a CGColor of its appearance now; nil on the page, which has none.
    func show(_ rows: [AddPaneMenu.Row], accent: String, line: CGColor?) {
        rule.isHidden = line == nil
        rule.layer?.backgroundColor = line
        guard rows != shown.rows || accent != shown.accent else { return }
        shown = (rows, accent)
        tiles.forEach { $0.removeFromSuperview() }
        tiles = rows.compactMap { row in
            guard let tile = NewTabTile(row, accent: NSColor(hex: accent)) else { return nil }
            tile.action = { [weak self] in self?.onPick(row.item) }
            addSubview(tile)
            return tile
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        rule.frame = NSRect(x: 16, y: 0, width: max(0, bounds.width - 32), height: 1)
        // In the bar the strip has room above and below; on the page the row is as tall as its tiles.
        let places = NewTabTiles.frames(count: tiles.count, width: bounds.width, top: rule.isHidden ? 0 : NewTabTiles.inset)
        for (index, tile) in tiles.enumerated() {
            tile.isHidden = index >= places.count
            if index < places.count { tile.frame = places[index] }
        }
    }

    /// cra://debug?newTabTile= : the tiles' titles, and one pressed by its title.
    var debugTitles: String { shown.rows.map(\.title).joined(separator: "|") }
    func debugPress(_ title: String) -> Bool {
        tiles.first { $0.accessibilityLabel() == title }?.accessibilityPerformPress() ?? false
    }
}

/// One tile, on Dia's measures: its picture leans and plays under the pointer, as in Add's menu. A click leaves the keys in the bar's field.
@MainActor
private final class NewTabTile: NSView, PointerHovering {
    var action: () -> Void = {}
    private let picture: LeaningPicture
    private let label = NSTextField.sidebarLabel(size: Design.TypeSize.body, weight: .regular)
    private(set) var pointerHovered = false

    init?(_ row: AddPaneMenu.Row, accent: NSColor) {
        let tile = NewTabTiles.tile, scale = NewTabTiles.scale
        let size = CGSize(width: AddPaneMenu.picture.width * scale, height: AddPaneMenu.picture.height * scale)
        let place = NSRect(x: (tile.width - size.width) / 2, y: NewTabTiles.pictureTop, width: size.width, height: size.height)
        guard let picture = LeaningPicture.make(row.item, frame: place, accent: accent) else { return nil }
        self.picture = picture
        super.init(frame: NSRect(origin: .zero, size: tile))
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.menuRow
        layer?.cornerCurve = .continuous
        label.stringValue = row.title
        label.textColor = .labelColor
        label.alignment = .center
        label.setAccessibilityElement(false)
        picture.setAccessibilityElement(false)
        addSubview(picture)
        addSubview(label)
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: 3, y: NewTabTiles.nameMiddle - height / 2, width: tile.width - 6, height: height)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }

    func pointerHoverChecked(_ inside: Bool) {
        guard inside != pointerHovered else { return }
        pointerHovered = inside
        let light = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .darkAqua
        let shade = Design.Ink.rowHover(light: light)
        layer?.backgroundColor = inside ? NSColor(white: CGFloat(shade.white), alpha: CGFloat(shade.alpha)).cgColor : nil
        picture.lean(inside)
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

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label.stringValue }
    override func accessibilityPerformPress() -> Bool {
        action()
        return true
    }
}
