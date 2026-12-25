import AppKit
import CraCore

/// Add's Customize (after Dia's; not in Arc; CraCore AddTileList): the tiles that show in their order, each with a handle
/// to drag it by and a ×, and the rest under them with a +. Every change is kept at once.
@MainActor
final class AddPaneCustomizeView: NSView {
    var onDone: () -> Void = {}
    /// It got taller or shorter.
    var onHeight: (CGFloat) -> Void = { _ in }
    private var list: AddTileList
    private let offers: (String) -> Bool
    private let colors: SidebarCreationMenuColors
    /// The new order, nil for the one Add starts with.
    private let onChange: ([String]?) -> Void
    private var rows: [String: AddPaneCustomizeRow] = [:]
    private var layoutNow = AddTileList.Layout(shown: [], rest: [])
    private let rule = NSView()
    private let heading = NSTextField.sidebarLabel(size: Design.TypeSize.body, weight: .semibold)

    init(list: AddTileList, offers: @escaping (String) -> Bool, colors: SidebarCreationMenuColors, onChange: @escaping ([String]?) -> Void) {
        (self.list, self.offers, self.colors, self.onChange) = (list, offers, colors, onChange)
        super.init(frame: NSRect(x: 0, y: 0, width: AddPaneMenu.width, height: 0))
        let bar = AddTileList.barHeight, wide = AddPaneMenu.width
        addLabel(L10n.tr("Customize"), weight: .semibold, ink: colors.ink, middle: bar / 2)
        addLabel(L10n.tr("Choose up to 8 actions"), weight: .regular, ink: colors.shortcut, middle: bar + AddTileList.noteHeight / 2 - 2)
        let reset = textButton(L10n.tr("Reset"), ink: colors.shortcut, action: #selector(resetPressed))
        reset.setFrameOrigin(NSPoint(x: 2 * AddPaneMenu.inset, y: (bar - reset.frame.height) / 2))
        let done = textButton(L10n.tr("Done"), ink: colors.ink, action: #selector(donePressed))
        done.setFrameOrigin(NSPoint(x: wide - 2 * AddPaneMenu.inset - done.frame.width, y: (bar - done.frame.height) / 2))
        for (view, y) in [(NSView(), bar), (rule, 0)] {
            view.frame = NSRect(x: 0, y: y, width: wide, height: 1)
            view.wantsLayer = true
            view.layer?.backgroundColor = colors.separator.cgColor
            addSubview(view)
        }
        heading.stringValue = L10n.tr("Not Shown")
        heading.textColor = colors.shortcut
        addSubview(heading)
        place(animated: false)
        setFrameSize(NSSize(width: wide, height: layoutNow.height))
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func addLabel(_ text: String, weight: NSFont.Weight, ink: NSColor, middle: CGFloat) {
        let label = NSTextField.sidebarLabel(size: Design.TypeSize.body, weight: weight)
        label.stringValue = text
        label.textColor = ink
        label.alignment = .center
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: 0, y: middle - height / 2, width: AddPaneMenu.width, height: height)
        addSubview(label)
    }

    private func textButton(_ title: String, ink: NSColor, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: Design.TypeSize.body, weight: .medium), .foregroundColor: ink])
        button.sizeToFit()
        addSubview(button)
        return button
    }

    // MARK: Rows

    private var shown: [String] { list.shown.filter(offers) }

    /// Every row to its place, but the one under the pointer's drag.
    private func place(animated: Bool, but dragged: String? = nil) {
        let shown = self.shown, rest = list.rest.filter(offers)
        layoutNow = AddTileList.Layout(shown: shown, rest: rest)
        for key in shown + rest where rows[key] == nil {
            guard let item = AddPaneMenu.row(key) else { continue }
            let row = AddPaneCustomizeRow(key: key, item: item, colors: colors)
            row.owner = self
            rows[key] = row
            addSubview(row)
        }
        for (key, row) in rows {
            let shows = shown.contains(key)
            row.show(shows: shows, enabled: shows ? shown.count > 1 : !list.isFull)
        }
        let moves = animated && !ReduceMotion.isOn
        NSAnimationContext.runAnimationGroup { context in
            context.duration = moves ? AddTileList.settle : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            func put(_ view: NSView, _ frame: NSRect) { if moves { view.animator().frame = frame } else { view.frame = frame } }
            for (key, frame) in layoutNow.rows where key != dragged { if let row = rows[key] { put(row, frame) } }
            rule.isHidden = layoutNow.rule == nil
            heading.isHidden = layoutNow.heading == nil
            if let y = layoutNow.rule { put(rule, NSRect(x: 0, y: y, width: AddPaneMenu.width, height: 1)) }
            if let frame = layoutNow.heading {
                let height = heading.intrinsicContentSize.height
                put(heading, NSRect(x: frame.minX + 10, y: frame.midY - height / 2, width: frame.width - 20, height: height))
            }
        }
        if animated, frame.height != layoutNow.height {
            setFrameSize(NSSize(width: frame.width, height: layoutNow.height))
            onHeight(layoutNow.height)
        }
    }

    fileprivate func toggle(_ key: String) {
        let before = list
        if list.shown.contains(key) {
            // Never the last this window offers.
            if shown.count > 1 { list.remove(key) }
        } else {
            list.add(key)
        }
        guard list != before else { return }
        onChange(list.shown)
        place(animated: true)
    }

    fileprivate func canDrag(_ key: String) -> Bool { list.shown.contains(key) }

    /// The row held at `y`: it takes the place of the one its middle is over.
    fileprivate func drag(_ key: String, to y: CGFloat) {
        guard let row = rows[key], let first = shown.first.flatMap({ layoutNow.rows[$0] }),
              let last = shown.last.flatMap({ layoutNow.rows[$0] }) else { return }
        row.setFrameOrigin(NSPoint(x: row.frame.minX, y: min(max(y, first.minY), last.minY)))
        guard let over = shown.first(where: { layoutNow.rows[$0].map { $0.minY <= row.frame.midY && row.frame.midY < $0.maxY } == true }),
              over != key else { return }
        list.move(key, to: over)
        place(animated: true, but: key)
    }

    fileprivate func drop(_ key: String) {
        onChange(list.shown)
        place(animated: true)
    }

    @objc private func resetPressed() {
        list = AddTileList(order: nil)
        onChange(nil)
        place(animated: true)
    }

    @objc private func donePressed() { onDone() }

    /// Scenarios: the list as "page,note|easel,sheets", after "+key", "-key" or "reset".
    func debugStep(_ step: String) -> String {
        if step == "reset" { resetPressed() }
        if let sign = step.first, "+-".contains(sign) {
            let key = String(step.dropFirst())
            if list.shown.contains(key) == (sign == "-") { toggle(key) }
        }
        return shown.joined(separator: ",") + "|" + list.rest.filter(offers).joined(separator: ",")
    }
}

/// One tile in Customize: its handle, icon and name, what a site's tile makes, and × or +.
@MainActor
private final class AddPaneCustomizeRow: NSView, PointerHovering {
    weak var owner: AddPaneCustomizeView?
    private let key: String, title: String
    private let colors: SidebarCreationMenuColors
    private let handle = NSImageView(), icon = NSImageView()
    private let button = NSButton()
    private(set) var pointerHovered = false
    private var shows = false
    /// Where in the row the pointer holds it.
    private var grab: CGFloat?, dragged = false

    init(key: String, item: AddPaneMenu.Row, colors: SidebarCreationMenuColors) {
        let site = SiteNewPage.named(key)
        (self.key, self.colors, title) = (key, colors, site?.site ?? item.title)
        super.init(frame: NSRect(x: AddPaneMenu.inset, y: 0, width: AddPaneMenu.width - 2 * AddPaneMenu.inset, height: AddTileList.rowHeight))
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.menuRow
        layer?.cornerCurve = .continuous
        let middle = frame.height / 2
        handle.frame = NSRect(x: 8, y: middle - 8, width: 16, height: 16)
        handle.image = SidebarSymbols.image("line.3.horizontal", size: Design.TypeSize.caption, weight: .regular)
        handle.imageScaling = .scaleNone
        handle.contentTintColor = colors.shortcut
        handle.setAccessibilityElement(false)
        icon.frame = NSRect(x: 34, y: middle - 8, width: 16, height: 16)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        let name = label(title, ink: colors.ink)
        name.setFrameOrigin(NSPoint(x: 58, y: middle - name.frame.height / 2))
        addSubview(handle)
        addSubview(icon)
        addSubview(name)
        if let site {
            let makes = label(site.makes, ink: colors.shortcut)
            makes.setFrameOrigin(NSPoint(x: name.frame.maxX + 4, y: middle - makes.frame.height / 2))
            addSubview(makes)
        } else {
            icon.image = item.item.icon.flatMap { PartIconImage.glyph($0) }
            icon.contentTintColor = colors.ink
        }
        button.frame = NSRect(x: frame.width - 32, y: middle - 12, width: 24, height: 24)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.contentTintColor = colors.shortcut
        button.target = self
        button.action = #selector(pressed)
        addSubview(button)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, frame.contains(point) else { return nil }
        return button.frame.contains(convert(point, from: superview)) ? button : self
    }

    private func label(_ text: String, ink: NSColor) -> NSTextField {
        let label = NSTextField.sidebarLabel(size: Design.TypeSize.body, weight: .medium)
        label.stringValue = text
        label.textColor = ink
        label.setFrameSize(label.intrinsicContentSize)
        return label
    }

    func show(shows: Bool, enabled: Bool) {
        self.shows = shows
        handle.isHidden = !shows
        button.isEnabled = enabled
        button.image = SidebarSymbols.image(shows ? "xmark" : "plus", size: Design.TypeSize.caption, weight: .semibold)
        button.setAccessibilityLabel(shows ? L10n.tr("Remove \(title)") : L10n.tr("Add \(title)"))
        guard let site = SiteNewPage.named(key) else { return }
        showIcon(of: site, SiteTileIcon.image(site, fetches: shows) { [weak self] in
            self?.showIcon(of: site, SiteTileIcon.image(site, fetches: false))
        })
    }

    private func showIcon(of site: SiteNewPage, _ image: NSImage?) {
        icon.image = image ?? SidebarSymbols.image("globe", size: Design.TypeSize.body, weight: .regular)
        icon.contentTintColor = image == nil ? colors.ink : nil
    }

    @objc private func pressed() { owner?.toggle(key) }

    func pointerHoverChecked(_ inside: Bool) {
        guard inside != pointerHovered else { return }
        pointerHovered = inside
        layer?.backgroundColor = inside ? colors.hover.cgColor : nil
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { if grab == nil { pointerHoverChecked(false) } }

    override func mouseDown(with event: NSEvent) {
        dragged = false
        grab = convert(event.locationInWindow, from: nil).y
    }
    override func mouseDragged(with event: NSEvent) {
        guard let grab, let owner, owner.canDrag(key) else { return }
        if !dragged { layer?.zPosition = 1 }
        dragged = true
        owner.drag(key, to: owner.convert(event.locationInWindow, from: nil).y - grab)
    }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        grab = nil
        layer?.zPosition = 0
        if dragged { owner?.drop(key) } else if !shows, inside, button.isEnabled { owner?.toggle(key) }
        dragged = false
        pointerHoverChecked(inside)
    }
}
