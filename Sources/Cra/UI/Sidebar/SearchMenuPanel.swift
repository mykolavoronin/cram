import AppKit
import CraCore

/// The menu under the magnifying glass (CraCore's SearchMenu): what it lists from the window's store, its panel and the
/// one beside a row, the keys, and what a pick does. It opens and closes at once, as Dia's does.
@MainActor
final class SearchMenuController: NSObject {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let favicons: FaviconCache
    private weak var parent: NSWindow?
    private var panel: SearchMenuPanel?
    private var side: SearchMenuPanel?
    private var sideOf: SearchMenu.Submenu?
    private var sideWork: DispatchWorkItem?
    private var content = SearchMenu.Content()
    /// ↑ and ↓ move in the submenu.
    private var keysInSide = false
    private var monitors: [Any] = []
    private var anchor = NSRect.zero

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, favicons: FaviconCache) {
        self.store = store
        self.ui = ui
        self.actions = actions
        self.favicons = favicons
        super.init()
    }

    var isOpen: Bool { panel != nil }

    /// Opens under `button` (a rect on screen), or closes.
    func toggle(under button: NSRect, in window: NSWindow) {
        if isOpen { close(); return }
        content = gather()
        parent = window
        anchor = button
        let p = SearchMenuPanel(field: true, dark: SystemAppearance.shared.isDark, picture: { [weak self] in self?.picture($0) })
        p.list.onHover = { [weak self] in self?.hovered($0) }
        p.list.onPick = { [weak self] in self?.pick($0) }
        p.onType = { [weak self] in self?.typed($0) }
        p.onCommand = { [weak self] in self?.command($0) ?? false }
        panel = p
        ui.searchMenuOpen = true
        show(SearchMenu.rows(query: "", content))
        window.addChildWindow(p, ordered: .above)
        // A test copy behind other apps leaves the keyboard to the person at the Mac.
        if HitchMonitor.background { p.orderFront(nil) } else { p.makeKeyAndOrderFront(nil) }
        p.focusField()
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] e in
            guard let self, e.window !== self.panel, e.window !== self.side else { return e }
            let onAnchor = self.anchor.contains(NSEvent.mouseLocation)
            self.close()
            guard onAnchor else { return e }
            // The button acts on mouse-up: that one goes no further either, or it opens the menu again.
            var up: Any?
            up = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { _ in
                if let m = up { NSEvent.removeMonitor(m) }
                up = nil
                return nil
            }
            return nil
        } as Any)
        if !HitchMonitor.background {
            NotificationCenter.default.addObserver(self, selector: #selector(lostKeys), name: NSWindow.didResignKeyNotification, object: p)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(lostKeys), name: NSWindow.willCloseNotification, object: window)
    }

    @objc private func lostKeys() { close() }

    func close() {
        guard let p = panel else { return }
        panel = nil
        ui.searchMenuOpen = false
        closeSide()
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        NotificationCenter.default.removeObserver(self)
        let hadKeys = p.isKeyWindow
        p.parent?.removeChildWindow(p)
        p.orderOut(nil)
        if hadKeys { parent?.makeKey() }
    }

    // MARK: What it lists

    private func gather() -> SearchMenu.Content {
        let window = ui.windowID
        let space = store.focusedSpaceID(window: window)
        let own = store.isStandalone(space: space), incognito = store.isIncognito(space: space)
        let profile = store.profileID(space: space)
        let tabs = store.profileTabs(window: window)
        let today = Set((own ? [space] : store.orderedSpaces.map(\.id)).compactMap { store.space($0)?.todayContainerID }
            .flatMap { store.tabs(under: $0) }.map(\.id))
        let selected = store.selectedTabID(window: window)
        func item(_ t: SidebarItem) -> SearchMenu.Item { .init(.tab(t.id), title: t.displayTitle, url: t.tab?.url ?? "") }
        // A favorite or pinned tab whose page was let go is a bookmark, not an open tab.
        let open = tabs.filter { today.contains($0.id) || ui.loadedTabIDs.contains($0.id) || $0.id == selected }
            .sorted { a, b in
                if (a.id == selected) != (b.id == selected) { return a.id == selected }
                return (a.tab?.timeLastActiveAt ?? a.createdAt) > (b.tab?.timeLastActiveAt ?? b.createdAt)
            }
        var c = SearchMenu.Content(open: open.map(item))
        // An incognito window tells nothing of the others, and nothing of its own stays.
        guard !incognito else { return c }
        c.closed = store.archive.lazy.filter { entry in
            entry.previewURL != nil && CommandBarProfileScope.suggests(entry, spaceProfile: { self.store.profileID(space: $0) }, on: profile)
        }.prefix(Self.searched).map { .init(.closed($0.id), title: $0.item.displayTitle, url: $0.previewURL ?? "") }
        c.history = store.history.values.filter { CommandBarProfileScope.suggests($0, on: profile) }
            .sorted { $0.lastVisit > $1.lastVisit }.prefix(Self.searched)
            .map { .init(.page($0.url), title: $0.title.isEmpty ? SuggestionEngine.humanURL($0.url) : $0.title, url: $0.url) }
        c.files = DownloadHistory.shared.library(query: "").lazy.compactMap { row -> SearchMenu.Item? in
            guard case .finished(let e) = row else { return nil }
            return .init(.file(e.path), title: e.name, detail: L10n.ago(e.date))
        }.prefix(Self.searched).map { $0 }
        guard !own, let s = store.space(space) else { return c }
        let favorites = store.tabs(under: s.favoritesContainerID)
        c.favorites = favorites.map(item)
        c.pinned = store.tabs(under: s.pinnedContainerID).map(item)
        c.canAddFavorite = selected.map { id in !favorites.contains { $0.id == id } } ?? false
        return c
    }

    /// Typing looks through this many of each, the newest.
    private static let searched = 1000

    private func picture(_ item: SearchMenu.Item) -> SearchMenuPicture {
        func symbol(_ name: String) -> SearchMenuPicture { .symbol(name) }
        func site(_ key: String?) -> SearchMenuPicture {
            favicons.image(forKey: key ?? FaviconKey.sectionKey(for: item.url)).map(SearchMenuPicture.site) ?? .symbol("globe")
        }
        switch item.target {
        case .tab(let id): return site(store.item(id)?.tab?.iconKey)
        case .closed(let id): return site(store.archive.first { $0.id == id }?.item.tab?.iconKey)
        case .page: return site(nil)
        case .file(let path):
            return .file(DownloadHistory.shared.thumbnail(for: path) ?? NSWorkspace.shared.icon(forFile: path))
        case .submenu(.open), .submenu(.closed): return symbol("ellipsis")
        case .submenu(.files): return symbol("doc")
        case .submenu(.history): return symbol("clock")
        case .submenu(.bookmarks): return symbol("bookmark")
        case .all: return symbol("ellipsis")
        case .addToFavorites: return symbol("pin")
        case .search: return symbol("magnifyingglass")
        }
    }

    // MARK: Rows and keys

    private func show(_ rows: [SearchMenu.Row]) {
        guard let p = panel, let window = parent else { return }
        closeSide()
        p.list.show(rows, top: SearchMenu.fieldHeight, width: SearchMenu.width)
        p.list.lastFile = content.files.first.map(picture)
        p.list.selected = SearchMenu.step(from: nil, by: 1, in: rows)
        p.place(at: SearchMenu.origin(button: anchor, size: p.cardSize, screen: screen(window)))
    }

    private func screen(_ window: NSWindow) -> NSRect {
        let centre = NSPoint(x: anchor.midX, y: anchor.midY)
        return (NSScreen.screens.first { $0.frame.contains(centre) } ?? window.screen)?.visibleFrame ?? window.frame
    }

    private func typed(_ text: String) { show(SearchMenu.rows(query: text, content)) }

    private func hovered(_ row: Int?) {
        guard let p = panel, let row else { sideWork?.cancel(); return }
        keysInSide = false
        side?.list.selected = nil
        p.list.selected = row
        sideWork?.cancel()
        let opens = submenu(at: row)
        guard opens != sideOf else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if let opens { self.openSide(opens, row: row) } else { self.closeSide() }
        }
        sideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + SearchMenu.submenuDelay, execute: work)
    }

    private func submenu(at row: Int?) -> SearchMenu.Submenu? {
        guard let p = panel, let row, p.list.rows.indices.contains(row), case .submenu(let s)? = p.list.rows[row].item?.target else { return nil }
        return s
    }

    private func openSide(_ s: SearchMenu.Submenu, row: Int) {
        guard let p = panel, sideOf != s else { return }
        closeSide()
        let rows = SearchMenu.submenu(s, content)
        guard !rows.isEmpty else { return }
        let panel = SearchMenuPanel(field: false, dark: SystemAppearance.shared.isDark, picture: { [weak self] in self?.picture($0) })
        panel.list.show(rows, top: SearchMenu.inset, width: SearchMenu.submenuWidth)
        panel.list.onHover = { [weak self, weak panel] at in
            guard let self, let at else { return }
            // The way there may cross other rows: the one it hangs from is lit again.
            self.sideWork?.cancel()
            self.keysInSide = true
            self.panel?.list.selected = row
            panel?.list.selected = at
        }
        panel.list.onPick = { [weak self] in self?.pick($0) }
        let on = p.convertToScreen(p.list.convert(p.list.frames[row], to: nil))
        panel.place(at: SearchMenu.submenuOrigin(row: on, panel: p.frame, size: panel.cardSize, screen: screen(p)))
        p.addChildWindow(panel, ordered: .above)
        side = panel
        sideOf = s
    }

    private func closeSide() {
        sideWork?.cancel()
        keysInSide = false
        sideOf = nil
        guard let s = side else { return }
        side = nil
        s.parent?.removeChildWindow(s)
        s.orderOut(nil)
    }

    /// The field's keys; true for one taken here.
    private func command(_ selector: Selector) -> Bool {
        guard let p = panel else { return false }
        let list = keysInSide ? side?.list ?? p.list : p.list
        switch selector {
        case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
            if !keysInSide { closeSide() }
            list.selected = SearchMenu.step(from: list.selected, by: selector == #selector(NSResponder.moveDown(_:)) ? 1 : -1, in: list.rows)
            return true
        case #selector(NSResponder.moveRight(_:)):
            guard !keysInSide, let row = p.list.selected, let s = submenu(at: row) else { return false }
            openSide(s, row: row)
            keysInSide = side != nil
            if let l = side?.list { l.selected = SearchMenu.step(from: nil, by: 1, in: l.rows) }
            return true
        case #selector(NSResponder.moveLeft(_:)):
            guard keysInSide else { return false }
            closeSide()
            return true
        case #selector(NSResponder.insertNewline(_:)):
            if let row = list.selected, let item = list.rows[row].item { pick(item) }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            close()
            return true
        default:
            return false
        }
    }

    private func pick(_ item: SearchMenu.Item) {
        if case .submenu(let s) = item.target {
            // A click doesn't wait for the pointer's rest.
            if let p = panel, let row = p.list.rows.firstIndex(where: { $0.item == item }) { openSide(s, row: row) }
            return
        }
        close()
        switch item.target {
        case .tab(let id): store.selectTab(id, window: ui.windowID)
        case .closed(let id): store.restoreArchived(id)
        case .page(let url): actions.openURL(url)
        case .file(let path): NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .all(.files): actions.showLibrary(.downloads)
        case .all(.history): actions.performAction(HistoryPage.action)
        case .all: actions.showLibrary(.archive)
        case .addToFavorites:
            if let id = store.selectedTabID(window: ui.windowID) { store.addToFavorites(id, in: store.focusedSpaceID(window: ui.windowID)) }
        case .search(let text): actions.openTyped(text)
        case .submenu: break
        }
    }

    // MARK: Scenarios

    /// cra://debug?searchMenu=: the rows of the menu and of the one beside it, "none" while it is closed.
    var debugRows: String {
        guard let p = panel else { return "none" }
        func line(_ l: SearchMenuList) -> String {
            l.rows.indices.map { i in
                let mark = l.selected == i ? "*" : ""
                switch l.rows[i] {
                case .heading(let t): return "[\(t)]"
                case .separator: return "-"
                case .item(let item): return mark + item.title + (item.opensSubmenu ? ">" : "")
                }
            }.joined(separator: ",")
        }
        return line(p.list) + (side.map { " | " + line($0.list) } ?? "")
    }

    func debugEnter(_ text: String) { panel?.enter(text) }
    func debugKey(_ name: String) -> Bool {
        let selectors: [String: Selector] = ["down": #selector(NSResponder.moveDown(_:)), "up": #selector(NSResponder.moveUp(_:)),
                                             "right": #selector(NSResponder.moveRight(_:)), "left": #selector(NSResponder.moveLeft(_:)),
                                             "return": #selector(NSResponder.insertNewline(_:)), "esc": #selector(NSResponder.cancelOperation(_:))]
        return selectors[name].map(command) ?? false
    }
}

enum SearchMenuPicture {
    /// A page's icon, 16 pt.
    case site(NSImage)
    case symbol(String)
    /// A file as it looks, or its type's icon.
    case file(NSImage)
}

/// The rounded panel in a row card's quiet colours: the field when it has one, and the rows.
final class SearchMenuPanel: NSPanel, NSTextFieldDelegate {
    let list: SearchMenuList
    var onType: (String) -> Void = { _ in }
    var onCommand: (Selector) -> Bool = { _ in false }
    private let field = NSTextField()
    private let glass = NSImageView()
    private let keys = NSTextField(labelWithString: "")
    private let hasField: Bool
    private let card = NSView()

    init(field hasField: Bool, dark: Bool, picture: @escaping (SearchMenu.Item) -> SearchMenuPicture?) {
        self.hasField = hasField
        let tones = TabHoverCardTones(dark: dark)
        list = SearchMenuList(tones: tones, picture: picture)
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        animationBehavior = .none
        appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        card.wantsLayer = true
        card.layer?.backgroundColor = SearchMenuList.color(tones.fill).cgColor
        card.layer?.borderColor = SearchMenuList.color(tones.ring).cgColor
        card.layer?.borderWidth = TabHoverCardMetrics.ring
        card.layer?.cornerRadius = SearchMenu.corner
        card.layer?.cornerCurve = .continuous
        contentView = card
        card.addSubview(list)
        guard hasField else { return }
        glass.image = SidebarSymbols.image("magnifyingglass", size: 14, weight: .medium)
        glass.contentTintColor = SearchMenuList.color(tones.site)
        glass.imageScaling = .scaleNone
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: SearchMenu.fieldSize)
        field.textColor = SearchMenuList.color(tones.title)
        field.placeholderAttributedString = NSAttributedString(string: L10n.tr("Search"), attributes: [
            .font: NSFont.systemFont(ofSize: SearchMenu.fieldSize), .foregroundColor: SearchMenuList.color(tones.glyph),
        ])
        field.cell?.isScrollable = true
        field.cell?.usesSingleLineMode = true
        field.delegate = self
        keys.stringValue = KeyBindingRegistry.shared.action("searchMenu")?.primary?.display ?? ""
        keys.font = .systemFont(ofSize: SearchMenu.keysSize)
        keys.textColor = SearchMenuList.color(tones.glyph)
        for v in [glass, field, keys] { list.addSubview(v) }
    }

    override var canBecomeKey: Bool { hasField }
    override var canBecomeMain: Bool { false }

    var cardSize: NSSize { list.fittingCard }

    func place(at origin: CGPoint) {
        setFrame(NSRect(origin: origin, size: cardSize), display: true)
        list.frame = NSRect(origin: .zero, size: cardSize)
        invalidateShadow()
        guard hasField else { return }
        let mid = SearchMenu.fieldHeight / 2, w = cardSize.width
        keys.sizeToFit()
        keys.frame.origin = CGPoint(x: w - 16 - keys.frame.width, y: mid - keys.frame.height / 2)
        glass.frame = NSRect(x: SearchMenu.iconCentre - 9, y: mid - 9, width: 20, height: 18)
        // A field draws its text 2 pt in from its frame.
        field.frame = NSRect(x: SearchMenu.titleX - 1, y: mid - 11, width: keys.frame.minX - 8 - SearchMenu.titleX, height: 22)
    }

    func focusField() { makeFirstResponder(field) }
    func enter(_ text: String) {
        field.stringValue = text
        typed()
    }

    private func typed() {
        // The shortcut is only for an empty field, as the prompt.
        keys.isHidden = !field.stringValue.isEmpty
        onType(field.stringValue)
    }
    func controlTextDidChange(_ note: Notification) { typed() }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        // → and ← are the text's while there is some.
        if !field.stringValue.isEmpty, selector == #selector(NSResponder.moveRight(_:)) || selector == #selector(NSResponder.moveLeft(_:)) { return false }
        return onCommand(selector)
    }
}

/// The rows, drawn: headings, lines, and items with a picture and a title, the selected one filled.
final class SearchMenuList: NSView {
    private(set) var rows: [SearchMenu.Row] = []
    private(set) var frames: [CGRect] = []
    private(set) var fittingCard = NSSize.zero
    var selected: Int? { didSet { if selected != oldValue { needsDisplay = true } } }
    /// The newest file's look, which leans out of the Files row.
    var lastFile: SearchMenuPicture?
    var onHover: (Int?) -> Void = { _ in }
    var onPick: (SearchMenu.Item) -> Void = { _ in }
    private let tones: TabHoverCardTones
    private let picture: (SearchMenu.Item) -> SearchMenuPicture?

    init(tones: TabHoverCardTones, picture: @escaping (SearchMenu.Item) -> SearchMenuPicture?) {
        self.tones = tones
        self.picture = picture
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.menu)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    static func color(_ i: TabHoverCardTones.Ink) -> NSColor { NSColor(srgbRed: i.rgb.r, green: i.rgb.g, blue: i.rgb.b, alpha: i.alpha) }

    func show(_ rows: [SearchMenu.Row], top: CGFloat, width: CGFloat) {
        self.rows = rows
        let l = SearchMenu.layout(rows, top: top, width: width)
        frames = l.frames
        fittingCard = NSSize(width: width, height: l.height)
        selected = nil
        needsDisplay = true
    }

    private func item(at event: NSEvent) -> Int? {
        let p = convert(event.locationInWindow, from: nil)
        // The gaps between rows belong to the row above, so the fill never goes out on the way.
        return frames.indices.first { rows[$0].item != nil && frames[$0].insetBy(dx: 0, dy: -SearchMenu.rowGap / 2).contains(p) }
    }

    private var lastHover: Int?
    override func mouseMoved(with event: NSEvent) {
        let at = item(at: event)
        guard at != lastHover else { return }
        lastHover = at
        onHover(at)
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        lastHover = nil
        onHover(nil)
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if let at = item(at: event), let item = rows[at].item { onPick(item) }
    }

    override func accessibilityChildren() -> [Any]? {
        let items = rows.indices.compactMap { i -> Any? in
            guard let item = rows[i].item, let window else { return nil }
            let e = SearchMenuElement { [weak self] in self?.onPick(item) }
            e.setAccessibilityRole(.menuItem)
            e.setAccessibilityLabel(item.title)
            e.setAccessibilityParent(self)
            e.setAccessibilityFrame(window.convertToScreen(convert(frames[i], to: nil)))
            return e
        }
        return items + subviews.map { $0 as Any }
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, row) in rows.enumerated() where frames[i].insetBy(dx: 0, dy: -4).intersects(dirtyRect) {
            let f = frames[i]
            switch row {
            case .separator:
                Self.color(tones.ring).setFill()
                NSRect(x: f.minX, y: f.midY - 0.5, width: f.width, height: 1).fill()
            case .heading(let text):
                draw(text, x: f.minX + 10, middle: f.minY + 17.5, to: f.maxX - 10, font: .systemFont(ofSize: SearchMenu.headingSize, weight: .semibold), ink: tones.glyph)
            case .item(let item):
                if selected == i {
                    Self.color(tones.buttonHover).setFill()
                    NSBezierPath(continuousRect: f, radius: SearchMenu.rowCorner).fill()
                }
                draw(item, in: f)
            }
        }
    }

    private func draw(_ item: SearchMenu.Item, in f: NSRect) {
        var textX = SearchMenu.titleX, end = f.maxX - 10
        if item.opensSubmenu {
            if item.target == .submenu(.files), case .file(let image)? = lastFile { drawLeaning(image, in: f) }
            draw(symbol: "chevron.right", size: 10, centre: NSPoint(x: f.maxX - 13, y: f.midY))
            end -= 14
        }
        switch picture(item) {
        case .site(let image)?:
            draw(image, in: NSRect(x: SearchMenu.iconCentre - 8, y: f.midY - 8, width: 16, height: 16))
        case .symbol(let name)?:
            draw(symbol: name, size: 13, centre: NSPoint(x: SearchMenu.iconCentre, y: f.midY))
        case .file(let image)?:
            // A file in the submenu has its picture as tall as its row allows; found by typing, a page's size.
            let box = item.detail == nil ? NSRect(x: SearchMenu.iconCentre - 8, y: f.midY - 8, width: 16, height: 16)
                : NSRect(x: f.minX + 8, y: f.midY - 23, width: 38, height: 46)
            draw(image, in: Self.fit(image.size, in: box))
            if item.detail != nil { textX = box.maxX + 10 }
        case nil: break
        }
        let title = NSFont.systemFont(ofSize: SearchMenu.titleSize)
        if let detail = item.detail {
            draw(item.title, x: textX, middle: f.midY - 8, to: end, font: title, ink: tones.title)
            draw(detail, x: textX, middle: f.midY + 9, to: end, font: .systemFont(ofSize: SearchMenu.headingSize), ink: tones.site)
        } else {
            draw(item.title, x: textX, middle: f.midY, to: end, font: title, ink: tones.title)
        }
    }

    private func draw(_ text: String, x: CGFloat, middle: CGFloat, to end: CGFloat, font: NSFont, ink: TabHoverCardTones.Ink) {
        let cut = NSMutableParagraphStyle()
        cut.lineBreakMode = .byTruncatingTail
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: Self.color(ink), .paragraphStyle: cut])
        let h = ceil(s.size().height)
        s.draw(with: NSRect(x: x, y: (middle - h / 2).rounded(), width: max(0, end - x), height: h),
               options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    private func draw(symbol: String, size: CGFloat, centre: NSPoint) {
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .regular).applying(.init(paletteColors: [Self.color(tones.site)]))) else { return }
        let s = image.size
        draw(image, in: NSRect(x: centre.x - s.width / 2, y: centre.y - s.height / 2, width: s.width, height: s.height))
    }

    private func draw(_ image: NSImage, in rect: NSRect) {
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }

    private static func fit(_ size: NSSize, in box: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return box }
        let k = min(box.width / size.width, box.height / size.height)
        let s = NSSize(width: size.width * k, height: size.height * k)
        return NSRect(x: box.midX - s.width / 2, y: box.midY - s.height / 2, width: s.width, height: s.height)
    }

    /// The last file, a little turned, rising out of the row's lower edge, as a sheet left in a drawer.
    private func drawLeaning(_ image: NSImage, in f: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSRect(x: f.minX, y: f.minY - 3, width: f.width, height: f.height + 3).clip()
        let turn = NSAffineTransform()
        turn.translateX(by: f.maxX - 62, yBy: f.midY + 8)
        turn.rotate(byDegrees: 12)
        turn.concat()
        draw(image, in: Self.fit(image.size, in: NSRect(x: -17, y: -22, width: 34, height: 44)))
    }
}

/// One row for VoiceOver.
private final class SearchMenuElement: NSAccessibilityElement {
    private let press: () -> Void
    init(press: @escaping () -> Void) {
        self.press = press
        super.init()
    }
    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }
}
