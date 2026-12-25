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
        let pick: AddPaneMenu.Item
        let title: String
        let image: NSImage?
        /// A site's own icon keeps its colors; a glyph takes the menu's ink.
        var isGlyph = true
    }
    typealias Section = (heading: String?, items: [Item])

    private var items: [Item] = [], headings: [String] = []
    /// The first `tiles` items stand in tiles.
    private var tiles = 0
    private var places = AddPaneMenu.Layout(counts: [])
    private let colors: SidebarCreationMenuColors
    private let accent: NSColor
    private let sections: () -> [Section]
    private let onPick: (AddPaneMenu.Item?) -> Void
    /// Customize behind the "…", made as it opens.
    var customize: () -> AddPaneCustomizeView? = { nil }
    /// Everything but Customize, so the two can slide.
    private let page = AddPaneMenuPage()
    private var customizing: AddPaneCustomizeView?
    private var more = NSImageView()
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

    /// `sections`: what there is to add now, asked again as Customize closes.
    init(sections: @escaping () -> [Section], colors: SidebarCreationMenuColors, accent: NSColor,
         onPick: @escaping (AddPaneMenu.Item?) -> Void) {
        (self.sections, self.colors, self.accent, self.onPick) = (sections, colors, accent, onPick)
        super.init(frame: NSRect(x: 0, y: 0, width: AddPaneMenu.width, height: 0))
        wantsLayer = true
        layer?.backgroundColor = colors.fill.cgColor
        layer?.cornerRadius = Design.Radius.menu
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        setAccessibilityRole(.menu)
        shade.wantsLayer = true
        shade.layer?.backgroundColor = colors.hover.cgColor
        shade.layer?.cornerRadius = Design.Radius.menuRow
        shade.layer?.cornerCurve = .continuous
        addSubview(page)
        fill()
        setFrameSize(page.frame.size)
    }

    private func fill() {
        let shown = sections()
        items = shown.flatMap(\.items)
        headings = shown.compactMap(\.heading)
        tiles = shown.first?.items.count ?? 0
        places = AddPaneMenu.Layout(counts: shown.map(\.items.count))
        selected = nil
        icons = []
        page.subviews.forEach { $0.removeFromSuperview() }
        page.setFrameSize(NSSize(width: AddPaneMenu.width, height: places.height))
        shade.isHidden = true
        page.addSubview(shade)
        more = NSImageView(frame: places.more)
        more.image = SidebarSymbols.image("ellipsis", size: Design.TypeSize.body, weight: .semibold)
        more.imageScaling = .scaleNone
        more.contentTintColor = colors.shortcut
        more.toolTip = L10n.tr("Choose What Add Shows")
        more.setAccessibilityElement(true)
        more.setAccessibilityRole(.button)
        more.setAccessibilityLabel(L10n.tr("Choose What Add Shows"))
        page.addSubview(more)
        for y in places.rules {
            let rule = NSView(frame: NSRect(x: 0, y: y, width: AddPaneMenu.width, height: 1))
            rule.wantsLayer = true
            rule.layer?.backgroundColor = colors.separator.cgColor
            page.addSubview(rule)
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
            page.addSubview(button)
            let icon = picture(item, in: frame)
            icon.wantsLayer = true
            icon.setAccessibilityElement(false)
            page.addSubview(icon)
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

    // MARK: Customize

    /// The menu goes out to the left as Customize comes in from the right, and the card takes its height (Dia's, 0.25 s).
    func openCustomize() {
        guard customizing == nil, let sheet = customize() else { return }
        selected = nil
        sheet.onDone = { [weak self] in self?.closeCustomize() }
        sheet.onHeight = { [weak self] in self?.resize(to: $0, seconds: AddTileList.settle) {} }
        customizing = sheet
        sheet.setFrameOrigin(NSPoint(x: AddPaneMenu.width, y: 0))
        addSubview(sheet)
        page.setAccessibilityHidden(true)
        slide(page: -AddPaneMenu.width, sheet: sheet, to: 0, height: sheet.frame.height) {}
    }

    func closeCustomize() {
        guard let sheet = customizing else { return }
        customizing = nil
        fill()
        page.setAccessibilityHidden(false)
        slide(page: 0, sheet: sheet, to: AddPaneMenu.width, height: places.height) { sheet.removeFromSuperview() }
    }

    private func slide(page x: CGFloat, sheet: NSView, to sheetX: CGFloat, height: CGFloat, done: @escaping () -> Void) {
        let moves = !ReduceMotion.isOn
        resize(to: height, seconds: AddTileList.slide) { [page] in
            (moves ? page.animator() : page).setFrameOrigin(NSPoint(x: x, y: 0))
            (moves ? sheet.animator() : sheet).setFrameOrigin(NSPoint(x: sheetX, y: 0))
        } done: { done() }
    }

    /// The window's height with its top edge in place; `along` moves with it.
    private func resize(to height: CGFloat, seconds: Double, along: @escaping () -> Void, done: @escaping () -> Void = {}) {
        guard let window else { return done() }
        var frame = window.frame
        frame.origin.y = frame.maxY - height
        frame.size.height = height
        guard !ReduceMotion.isOn else {
            along()
            window.setFrame(frame, display: true)
            return done()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            along()
            window.animator().setFrame(frame, display: true)
        } completionHandler: { MainActor.assumeIsolated { done() } }
    }

    private func picture(_ item: Item, in frame: NSRect) -> NSView {
        let size = AddPaneMenu.picture
        let board = NSRect(x: frame.midX - size.width / 2, y: frame.minY + AddPaneMenu.pictureTop, width: size.width, height: size.height)
        if let drawn = LeaningPicture.make(item.pick, frame: board, accent: accent) { return drawn }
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
        page.addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return customizing == nil && hit != nil ? self : hit
    }

    func animate(opening: Bool, delegate: CAAnimationDelegate?) {
        ArcMenuMotion.animate(self, tip: convert(CGPoint(x: arrowX, y: 0), to: nil), opening: opening, delegate: delegate)
    }

    private func lean(_ index: Int, _ leans: Bool) {
        if index < tiles, icons.indices.contains(index) { (icons[index] as? LeaningPicture)?.lean(leans) }
    }

    @objc private func choose(_ sender: NSButton) { onPick(items[sender.tag].pick) }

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
        guard customizing == nil else { return }
        selected = index(at: event)
        more.contentTintColor = overMore(event) ? colors.ink : colors.shortcut
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        selected = nil
        more.contentTintColor = colors.shortcut
    }
    override func mouseDown(with event: NSEvent) {
        if overMore(event) { return openCustomize() }
        pressed = index(at: event)
    }
    override func mouseUp(with event: NSEvent) {
        if let pressed, customizing == nil, index(at: event) == pressed { onPick(items[pressed].pick) }
        pressed = nil
    }

    func handleKey(_ event: NSEvent) -> Bool {
        if customizing != nil {
            guard [53, 36, 76].contains(event.keyCode) else { return true }
            closeCustomize()
            return true
        }
        switch event.keyCode {
        case 53: onPick(nil)
        case 36, 76: if let selected { onPick(items[selected].pick) }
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
        onPick(items[index].pick)
        return true
    }
    /// "customize", "done", "reset", "+key" or "-key"; nil for anything else.
    func debugCustomize(_ step: String) -> String? {
        if step == "customize" { openCustomize() }
        guard let sheet = customizing else { return nil }
        if step == "done" { closeCustomize(); return debugRows }
        return sheet.debugStep(step)
    }
}

/// The menu's tiles and rows, y down.
private final class AddPaneMenuPage: NSView {
    override var isFlipped: Bool { true }
}

private final class AddPaneMenuCell: NSButtonCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {}
}

// MARK: What it adds

extension MainWindowController {
    func showAddMenu(from anchor: NSView) {
        guard let parent = anchor.window, let current = selectedTabID else { return }
        ArcTooltipController.shared.dismiss()
        let space = focusedSpace
        let tabs = store.tabs(under: space.todayContainerID).compactMap { item in
            item.tab.map { (id: item.id, title: item.displayTitle, url: $0.url) }
        }
        let panes = Set(store.paneTabIDs(for: current)), notes = isIncognito ? [] : NoteFiles.all()
        let menu = AddPaneMenuView(sections: { [weak self] in
            guard let self else { return [] }
            return AddPaneMenu.sections(tabs: tabs, panes: panes, notes: notes, incognito: self.isIncognito,
                                        order: self.store.settings.addMenuOrder, hidden: self.store.settings.addMenuHidden,
                                        hasAction: { KeyBindingRegistry.shared.action($0) != nil })
                .map { ($0.heading, $0.rows.map(self.addMenuItem)) }
        }, colors: backForwardMenuColors(), accent: NSColor(hex: space.theme.accentSource(systemDark: SystemAppearance.shared.isDark))) { [weak self] item in
            guard let self else { return }
            self.backForwardMenu.close()
            if let item { self.addPane(item) }
        }
        let button = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screen = parent.screen?.visibleFrame ?? button.insetBy(dx: -1000, dy: -1000)
        let frame = AddPaneMenu.frame(button: button, height: menu.frame.height, screen: screen, window: parent.frame)
        menu.arrowX = min(max(0, button.midX - frame.minX), frame.width)
        menu.customize = { [weak self] in
            guard let self else { return nil }
            return AddPaneCustomizeView(
                list: AddTileList(order: self.store.settings.addMenuOrder, hidden: self.store.settings.addMenuHidden),
                offers: { AddPaneMenu.row($0)?.item.actionID.map { KeyBindingRegistry.shared.action($0) != nil } ?? true },
                colors: self.backForwardMenuColors()) { [weak self] order in
                    self?.store.settings.addMenuOrder = order
                    if order == nil { self?.store.settings.addMenuHidden = AddPaneMenu.hiddenAtFirst }
                }
        }
        backForwardMenu.present(menu, frame: frame, from: anchor)
    }

    private func addMenuItem(_ row: AddPaneMenu.Row) -> AddPaneMenuView.Item {
        func glyph(_ symbol: String, size: CGFloat) -> AddPaneMenuView.Item {
            .init(pick: row.item, title: row.title, image: SidebarSymbols.image(symbol, size: size, weight: .regular))
        }
        switch row.item {
        case .page, .chat, .newNote, .newEasel, .schedule, .autopilot, .site:
            return .init(pick: row.item, title: row.title, image: nil)
        case .note: return .init(pick: row.item, title: row.title, image: SpaceListView.noteGlyph)
        case .tab(let id):
            guard let tab = store.item(id)?.tab else { return glyph("globe", size: Design.TypeSize.body) }
            if let native = SpaceListView.nativeGlyph(tab) { return .init(pick: row.item, title: row.title, image: native) }
            guard let icon = app.favicons.image(forKey: tab.iconKey) else { return glyph("globe", size: Design.TypeSize.body) }
            return .init(pick: row.item, title: row.title, image: icon, isGlyph: false)
        }
    }

    /// A pick opens beside the page, at the split's end, as Add Split View's pane does.
    func addPane(_ item: AddPaneMenu.Item) {
        switch item {
        case .page: addSplitPane()
        case .newNote: addPane(url: Note.url(UUID()))
        case .newEasel: addPane { EaselFiles.create().url }
        case .site(let key): if let page = SiteNewPage.named(key) { addPane(url: page.url) }
        case .note(let id): addPane(url: Note.url(id))
        case .tab(let id): openTabInSplit(id)
        case .chat, .schedule, .autopilot: if let id = item.actionID { sidebarActions.performAction(id) }
        }
    }

    private func addPane(url: String) { addPane { url } }

    /// `url` is asked for only once there is room, so a full split makes no easel.
    private func addPane(_ url: () -> String) {
        guard let current = selectedTabID else { return }
        guard store.takesPane(current) else { return showToast(L10n.tr("Cannot Add New Pane")) }
        guard store.addEmptyPane(nextTo: current, placement: .end, url: url(), window: windowID) != nil else { return }
        refresh()
    }

    /// Scenarios: the Add button pressed ("open"), the open menu's row with that title picked, or a step in its Customize.
    func debugAddMenu(_ step: String) -> String {
        if step == "open" {
            guard shell.debugPressAdd() else { return "no button" }
            return (backForwardMenu.content as? AddPaneMenuView)?.debugRows ?? "no menu"
        }
        let menu = backForwardMenu.content as? AddPaneMenuView
        if let said = menu?.debugCustomize(step) { return said }
        return menu?.debugPick(step) == true ? "picked" : "no row"
    }
}
