import AppKit
import SwiftUI

/// The toolbar's Add (after Dia's): a pill in the space's accent, its ink black or white by that color. Under
/// the pointer it darkens and its + turns to a page with a pane beside it; it gives way under a press as Cra's other buttons do.
@MainActor
final class ToolbarAddPill: NSView, PointerHovering {
    var action: () -> Void = {}
    private let icon = NSImageView()
    private let label = NSTextField.sidebarLabel(size: Design.TypeSize.body, weight: .medium)
    private var fill = NSColor.gray
    private var ink = NSColor.white
    private(set) var pointerHovered = false
    private var tip: ArcTooltipAnchorView?
    private static let side: CGFloat = 9, gap: CGFloat = 4, glyph: CGFloat = 12

    /// As wide as its word in the language Cra runs in.
    var width: CGFloat { ceil(label.attributedStringValue.size().width) + Self.glyph + Self.gap + 2 * Self.side }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        label.stringValue = L10n.tr("Add")
        label.setAccessibilityElement(false)
        icon.imageScaling = .scaleNone
        icon.setAccessibilityElement(false)
        addSubview(icon)
        addSubview(label)
        tip = ArcTooltipAnchorView.attach(to: self, help: L10n.tr("Add Beside This Page"))
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(fill hex: String) {
        fill = NSColor(hex: hex)
        ink = ToolbarColor.isLight(hex: hex) ? .black : .white
        icon.contentTintColor = ink
        label.textColor = ink
        refresh(fade: false)
    }

    private func refresh(fade: Bool) {
        icon.image = SidebarSymbols.image(pointerHovered ? "rectangle.righthalf.inset.filled" : "plus", size: Self.glyph, weight: .semibold)
        let shown = pointerHovered ? fill.blended(withFraction: 0.14, of: ink) ?? fill : fill
        SidebarHoverFade.fill(shown.cgColor, on: layer, fade: fade ? .field : nil)
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
        icon.frame = NSRect(x: Self.side, y: 0, width: Self.glyph, height: bounds.height)
        let size = label.intrinsicContentSize
        label.frame = NSRect(x: icon.frame.maxX + Self.gap - SidebarText.inset, y: (bounds.height - size.height) / 2,
                             width: bounds.width - icon.frame.maxX, height: size.height)
    }

    // MARK: Pointer, keyboard, VoiceOver

    func pointerHoverChecked(_ inside: Bool) {
        guard inside != pointerHovered else { return }
        pointerHovered = inside
        refresh(fade: true)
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
    /// Its own double clicks in the title bar's band, as ToolbarGlyphButton keeps them.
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
    override func drawFocusRingMask() {
        NSBezierPath(cgPath: Capsule().path(in: bounds).cgPath).fill()
    }
    override func keyDown(with event: NSEvent) {
        guard ToolbarKeyboard.presses(event) else { return super.keyDown(with: event) }
        action()
    }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label.stringValue }
    override func accessibilityPerformPress() -> Bool {
        action()
        return true
    }
}

/// The Add button's menu (AddPaneMenu has its items and places): Arc's menu colors in the space's theme, what is new in
/// tiles whose picture leans under the pointer, opening from the button with Arc's menu motion.
@MainActor
final class AddPaneMenuView: NSView, ArcMenuContent {
    struct Item {
        let title: String
        let image: NSImage?
        /// A site's own icon keeps its colors; a glyph takes the menu's ink.
        var isGlyph = true
        /// A tile's drawing, in `image`'s stead.
        var part: PartIcon?
    }

    private let items: [Item], headings: [String]
    /// The first `tiles` items stand in tiles.
    private let tiles: Int
    private let places: AddPaneMenu.Layout
    private let colors: SidebarCreationMenuColors
    private let onPick: (Int?) -> Void
    /// The "…" pressed, with its frame here.
    var onMore: (NSRect) -> Void = { _ in }
    private let more = NSImageView()
    private var icons: [NSView] = []
    /// Behind the picked item.
    private let shade = NSView()
    private var pressed: Int?
    private var selected: Int? {
        didSet {
            guard selected != oldValue else { return }
            shade.isHidden = selected == nil
            if let selected { shade.frame = places.items[selected] }
            for (index, leans) in [(oldValue, false), (selected, true)] { if let index { lean(index, leans) } }
        }
    }
    /// The button's middle: the menu opens from there.
    var arrowX: CGFloat = AddPaneMenu.width

    init(sections: [(heading: String?, items: [Item])], colors: SidebarCreationMenuColors, accent: NSColor, onPick: @escaping (Int?) -> Void) {
        items = sections.flatMap(\.items)
        headings = sections.compactMap(\.heading)
        tiles = sections.first?.items.count ?? 0
        places = AddPaneMenu.Layout(counts: sections.map(\.items.count))
        self.colors = colors
        self.onPick = onPick
        super.init(frame: NSRect(x: 0, y: 0, width: AddPaneMenu.width, height: places.height))
        wantsLayer = true
        layer?.backgroundColor = colors.fill.cgColor
        layer?.cornerRadius = Design.Radius.menu
        layer?.cornerCurve = .continuous
        setAccessibilityRole(.menu)
        shade.wantsLayer = true
        shade.layer?.backgroundColor = colors.hover.cgColor
        shade.layer?.cornerRadius = Design.Radius.menuRow
        shade.layer?.cornerCurve = .continuous
        shade.isHidden = true
        addSubview(shade)
        more.frame = places.more
        more.image = SidebarSymbols.image("ellipsis", size: Design.TypeSize.body, weight: .semibold)
        more.imageScaling = .scaleNone
        more.contentTintColor = colors.shortcut
        more.toolTip = L10n.tr("Choose What Add Shows")
        more.setAccessibilityElement(true)
        more.setAccessibilityRole(.menuButton)
        more.setAccessibilityLabel(L10n.tr("Choose What Add Shows"))
        addSubview(more)
        for y in places.rules {
            let rule = NSView(frame: NSRect(x: 0, y: y, width: AddPaneMenu.width, height: 1))
            rule.wantsLayer = true
            rule.layer?.backgroundColor = colors.separator.cgColor
            addSubview(rule)
        }
        for (heading, frame) in zip(headings, places.headings) {
            addLabel(heading, in: frame.insetBy(dx: 10, dy: 0), ink: colors.shortcut, weight: .semibold)
        }
        for (index, item) in items.enumerated() {
            let frame = places.items[index]
            let button = NSButton(frame: frame)
            button.cell = AddPaneMenuCell(textCell: item.title)
            button.isBordered = false
            button.setAccessibilityRole(.menuItem)
            button.setAccessibilityLabel(item.title)
            button.target = self
            button.action = #selector(choose(_:))
            button.tag = index
            addSubview(button)
            let icon = picture(item, in: frame, accent: accent)
            icon.wantsLayer = true
            icon.setAccessibilityElement(false)
            addSubview(icon)
            icons.append(icon)
            if index < tiles {
                addLabel(item.title, in: NSRect(x: frame.minX + 3, y: frame.maxY - 25, width: frame.width - 6, height: 18),
                         ink: colors.ink, weight: .medium, centred: true)
            } else {
                addLabel(item.title, in: NSRect(x: frame.minX + 36, y: frame.minY, width: frame.width - 46, height: frame.height),
                         ink: colors.ink, weight: .medium)
            }
        }
    }

    private func picture(_ item: Item, in frame: NSRect, accent: NSColor) -> NSView {
        if let part = item.part {
            let size = AddPaneMenu.picture
            return PartIconView(part, frame: NSRect(x: frame.midX - size.width / 2, y: frame.minY + AddPaneMenu.pictureTop,
                                                    width: size.width, height: size.height), accent: accent)
        }
        let icon = NSImageView(frame: NSRect(x: frame.minX + 10, y: frame.midY - 8, width: 16, height: 16))
        icon.image = item.image
        icon.imageScaling = .scaleProportionallyDown
        icon.contentTintColor = item.isGlyph ? colors.ink : nil
        return icon
    }

    private func addLabel(_ text: String, in frame: NSRect, ink: NSColor, weight: NSFont.Weight, centred: Bool = false) {
        let label = NSTextField.sidebarLabel(size: centred ? Design.TypeSize.tooltip : Design.TypeSize.body, weight: weight)
        label.stringValue = text
        label.textColor = ink
        label.alignment = centred ? .center : .natural
        label.setAccessibilityElement(false)
        let height = label.intrinsicContentSize.height
        label.frame = NSRect(x: frame.minX, y: frame.midY - height / 2, width: frame.width, height: height)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    func animate(opening: Bool, delegate: CAAnimationDelegate?) {
        ArcMenuMotion.animate(self, tip: convert(CGPoint(x: arrowX, y: 0), to: nil), opening: opening, delegate: delegate)
    }

    /// The tile's picture leans and grows about its middle, from where it is; it stays put with Reduce Motion on.
    private func lean(_ index: Int, _ leans: Bool) {
        guard index < tiles, !ReduceMotion.isOn, let layer = icons[index].layer else { return }
        let angle = CGFloat(leans ? AddPaneMenu.lean * .pi / 180 : 0), scale = CGFloat(leans ? AddPaneMenu.growth : 1)
        let x = (0.5 - layer.anchorPoint.x) * layer.bounds.width, y = (0.5 - layer.anchorPoint.y) * layer.bounds.height
        let up = leans ? -AddPaneMenu.rise : 0
        let turned = CGAffineTransform(translationX: -x, y: -y).concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: x, y: y + up))
        let target = CATransform3DMakeAffineTransform(turned)
        let move = CASpringAnimation(keyPath: "transform", spring: Design.Motion.lively)
        move.fromValue = NSValue(caTransform3D: layer.presentation()?.transform ?? layer.transform)
        move.toValue = NSValue(caTransform3D: target)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = target
        layer.add(move, forKey: "lean")
        CATransaction.commit()
        if leans { (icons[index] as? PartIconView)?.play() }
    }

    @objc private func choose(_ sender: NSButton) { onPick(sender.tag) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    private func index(at event: NSEvent) -> Int? {
        let point = convert(event.locationInWindow, from: nil)
        return places.items.firstIndex { $0.contains(point) }
    }

    private func overMore(_ event: NSEvent) -> Bool {
        places.more.contains(convert(event.locationInWindow, from: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        selected = index(at: event)
        more.contentTintColor = overMore(event) ? colors.ink : colors.shortcut
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        selected = nil
        more.contentTintColor = colors.shortcut
    }
    override func mouseDown(with event: NSEvent) {
        if overMore(event) { return onMore(places.more) }
        pressed = index(at: event)
    }
    override func mouseUp(with event: NSEvent) {
        if let pressed, index(at: event) == pressed { onPick(pressed) }
        pressed = nil
    }

    func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: onPick(nil)
        case 36, 76: if let selected { onPick(selected) }
        case 123: selected = places.step(from: selected, dx: -1, dy: 0)
        case 124: selected = places.step(from: selected, dx: 1, dy: 0)
        case 125: selected = places.step(from: selected, dx: 0, dy: 1)
        case 126: selected = places.step(from: selected, dx: 0, dy: -1)
        default: return false
        }
        return true
    }

    /// Scenarios: the items' titles, and one chosen by its title.
    var debugRows: String { items.map(\.title).joined(separator: "|") }
    func debugPick(_ title: String) -> Bool {
        guard let index = items.firstIndex(where: { $0.title == title }) else { return false }
        onPick(index)
        return true
    }
}

private final class AddPaneMenuCell: NSButtonCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {}
}

// MARK: What it adds

extension MainWindowController {
    func showAddMenu(from anchor: NSView) {
        guard let parent = anchor.window, let current = selectedTabID else { return }
        ArcTooltipController.shared.dismiss()
        let space = focusedSpace, hidden = store.settings.addMenuHidden
        let tabs = store.tabs(under: space.todayContainerID).compactMap { item in
            item.tab.map { (id: item.id, title: item.displayTitle, url: $0.url) }
        }
        let sections = AddPaneMenu.sections(tabs: tabs, panes: Set(store.paneTabIDs(for: current)),
                                            notes: isIncognito ? [] : NoteFiles.all(), incognito: isIncognito, hidden: hidden,
                                            hasAction: { KeyBindingRegistry.shared.action($0) != nil })
        let items = sections.flatMap { $0.rows.map(\.item) }
        let menu = AddPaneMenuView(sections: sections.map { ($0.heading, $0.rows.map(addMenuItem)) },
                                   colors: backForwardMenuColors(),
                                   accent: NSColor(hex: space.theme.accentSource(systemDark: SystemAppearance.shared.isDark))) { [weak self] index in
            guard let self else { return }
            self.backForwardMenu.close()
            if let index { self.addPane(items[index]) }
        }
        let button = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screen = parent.screen?.visibleFrame ?? button.insetBy(dx: -1000, dy: -1000)
        let frame = AddPaneMenu.frame(button: button, height: menu.frame.height, screen: screen)
        menu.arrowX = min(max(0, button.midX - frame.minX), frame.width)
        menu.onMore = { [weak self, weak menu, weak anchor] place in
            guard let self, let menu, let anchor else { return }
            let choices = self.addTileChoices { [weak self, weak anchor] key in
                guard let self, let anchor else { return }
                self.store.settings.addMenuHidden = AddPaneMenu.toggled(key, hidden: self.store.settings.addMenuHidden)
                self.backForwardMenu.close()
                self.showAddMenu(from: anchor)
            }
            choices.popUp(positioning: nil, at: NSPoint(x: place.minX, y: place.maxY), in: menu)
        }
        backForwardMenu.present(menu, frame: frame, from: anchor)
    }

    /// Behind the "…": every tile there can be, ticked when it shows.
    private func addTileChoices(_ pick: @escaping (String) -> Void) -> NSMenu {
        let menu = NSMenu(), hidden = store.settings.addMenuHidden
        for row in AddPaneMenu.allTiles(incognito: isIncognito, hasAction: { KeyBindingRegistry.shared.action($0) != nil }) {
            guard let key = row.item.tileKey else { continue }
            let item = BlockMenuItem(title: row.title) { pick(key) }
            item.state = hidden.contains(key) ? .off : .on
            menu.addItem(item)
        }
        return menu
    }

    private func addMenuItem(_ row: AddPaneMenu.Row) -> AddPaneMenuView.Item {
        func glyph(_ symbol: String, size: CGFloat) -> AddPaneMenuView.Item {
            .init(title: row.title, image: SidebarSymbols.image(symbol, size: size, weight: .regular))
        }
        switch row.item {
        case .page, .chat, .newNote, .newEasel, .schedule, .autopilot:
            return .init(title: row.title, image: nil, part: row.item.icon)
        case .note: return .init(title: row.title, image: SpaceListView.noteGlyph)
        case .tab(let id):
            guard let tab = store.item(id)?.tab else { return glyph("globe", size: Design.TypeSize.body) }
            if let native = SpaceListView.nativeGlyph(tab) { return .init(title: row.title, image: native) }
            guard let icon = app.favicons.image(forKey: tab.iconKey) else { return glyph("globe", size: Design.TypeSize.body) }
            return .init(title: row.title, image: icon, isGlyph: false)
        }
    }

    /// A pick opens beside the page, at the split's end, as Add Split View's pane does.
    func addPane(_ item: AddPaneMenu.Item) {
        switch item {
        case .page: addSplitPane()
        case .newNote: addPane(url: Note.url(UUID()))
        case .newEasel: addPane { EaselFiles.create().url }
        case .note(let id): addPane(url: Note.url(id))
        case .tab(let id): openTabInSplit(id)
        case .chat, .schedule, .autopilot: if let id = item.actionID { sidebarActions.performAction(id) }
        }
    }

    private func addPane(url: String) { addPane { url } }

    /// `url` is asked for only once there is room, so a full split makes no easel.
    private func addPane(_ url: () -> String) {
        guard let current = selectedTabID else { return }
        guard store.paneTabIDs(for: current).count < store.splitPaneLimit else { return showToast(L10n.tr("Cannot Add New Pane")) }
        guard store.addEmptyPane(nextTo: current, placement: .end, url: url(), window: windowID) != nil else { return }
        refresh()
    }

    /// Scenarios: the Add button pressed ("open"), or the open menu's row with that title picked.
    func debugAddMenu(_ step: String) -> String {
        if step == "open" {
            guard shell.debugPressAdd() else { return "no button" }
            return (backForwardMenu.content as? AddPaneMenuView)?.debugRows ?? "no menu"
        }
        return (backForwardMenu.content as? AddPaneMenuView)?.debugPick(step) == true ? "picked" : "no row"
    }
}
