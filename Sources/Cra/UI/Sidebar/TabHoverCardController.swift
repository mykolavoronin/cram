import AppKit

/// What a card shows and acts on, read once as it opens.
struct TabHoverCardContent {
    var id: UUID
    var title: String
    var url: String
    var icon: NSImage?
    /// The icon is one-colour and drawn for the other appearance than the card's.
    var flipIcon = false
    var tab: TabHoverCard.Tab
    var store: SidebarStore
    var actions: SidebarActions
    var ui: SidebarUIState
    /// What the tab's app has to show in the name's and the buttons' place.
    var app: AppCard?
    /// What a tab of several things holds, in the buttons' place (after Dia's); empty for a lone tab.
    var parts: [TabContent] = []

    @MainActor
    init(id: UUID, title: String, url: String, icon: NSImage?, flipIcon: Bool, tab: TabHoverCard.Tab, store: SidebarStore,
         actions: SidebarActions, ui: SidebarUIState) {
        (self.id, self.title, self.url, self.icon, self.flipIcon, self.tab) = (id, title, url, icon, flipIcon, tab)
        (self.store, self.actions, self.ui) = (store, actions, ui)
        app = AppCardReader.card(id, store: store, ui: ui)
    }

    @MainActor var slots: [TabHoverCard.Slot] {
        if !parts.isEmpty { return TabHoverCard.partsButtons(for: tab) }
        return switch app {
        case .song(let song): song.buttons
        case .chats: []
        case nil: TabHoverCard.buttons(for: tab)
        }
    }

    /// The song's cover, once it has loaded.
    @MainActor var artwork: NSImage? {
        guard case .song(let song) = app else { return nil }
        return NowPlayingArtwork.shared.picture(song.artwork)?.image
    }
}

/// A sidebar view a card can open for: a tab's row, or a favorite's tile.
@MainActor
protocol TabHoverCardHost: NSView {
    var cardIsTile: Bool { get }
    var cardPointed: Bool { get }
    /// The list or grid it is in.
    var cardList: NSView? { get }
    /// Whether the card may open now.
    var cardOpens: Bool { get }
    var cardContent: TabHoverCardContent? { get }
    /// Reads what the tab's app has to show, ahead of the card. False when there is nothing to read.
    func readCardApp() -> Bool
}

extension TabRowView: TabHoverCardHost {
    var cardIsTile: Bool { false }
    var cardPointed: Bool { isHovered }
    var cardList: NSView? { list }
    var cardOpens: Bool { list?.tabHoverCardOpens(self) == true }
    var cardContent: TabHoverCardContent? {
        guard let list, let m = model, let tab = list.tabHoverCardTab(self) else { return nil }
        let page = list.store.item(m.id)?.tab
        // The row's icon, which is nil where the page has none. A one-colour glyph flips for the card's fill, as the row's
        // does for the sidebar's, which may be the other appearance.
        let flip = m.icon != nil && list.favicons.glyphIsDark(forKey: page?.iconKey) == SystemAppearance.shared.isDark
        return TabHoverCardContent(id: m.id, title: m.title, url: page?.url ?? "", icon: m.icon, flipIcon: flip, tab: tab,
                                   store: list.store, actions: list.actions, ui: list.ui)
    }
    func readCardApp() -> Bool {
        guard let list, let id = model?.id, AppCardReader.applies(id, store: list.store, ui: list.ui) else { return false }
        AppCardReader.read(id, store: list.store, ui: list.ui)
        return true
    }
}

extension SplitRowView: TabHoverCardHost {
    var cardIsTile: Bool { false }
    var cardPointed: Bool { isHovered }
    var cardList: NSView? { list }
    var cardOpens: Bool { list?.tabHoverCardOpens(self) == true }
    var cardContent: TabHoverCardContent? {
        guard let list, let m = model, let first = m.cells.first?.id else { return nil }
        let id = list.store.item(m.id)?.split?.focusTabID ?? first
        var content = TabHoverCardContent(id: id, title: m.shownTitle, url: "", icon: nil, flipIcon: false,
                                          tab: TabHoverCard.Tab(pinned: !m.today, open: m.selected, blank: list.store.isBlank(space: list.store.spaceID(ofItem: m.id))), store: list.store, actions: list.actions, ui: list.ui)
        content.app = nil
        content.parts = Array(list.store.tabContents(of: id).prefix(TabHoverCard.partLimit))
        return content
    }
    func readCardApp() -> Bool { false }
}

/// Dia's card beside a resting sidebar tab or favorite (Settings ▸ Tabs ▸ "Tab card on hover", Cra's own; CraCore
/// TabHoverCard). It shows a moment after the pointer rests on the row or tile, with the page's icon, the tab's full name
/// and its site over Pin, Add to Favorites, Split View and Chat (or Ask on Page, while that is on).
/// It takes the pointer, and goes once the pointer has left both the row and the card; a click on a button, a press on
/// the row, its menu, a scroll, the row leaving the list, Cra going to the back or the row's window closing take it away
/// at once.
@MainActor
final class TabHoverCardController {
    static let shared = TabHoverCardController()

    private var panel: TabHoverCardPanel?
    /// The row whose card is up.
    private weak var anchor: (any TabHoverCardHost)?
    /// The row whose card waits for the pointer to rest.
    private weak var next: (any TabHoverCardHost)?
    private var showWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    /// The shown card's buttons, left to right.
    private var slots: [TabHoverCard.Slot] = []
    /// What the card up shows, to tell when its app has something new.
    private var shown: TabHoverCardContent?
    private var tick: DispatchWorkItem?

    /// The row whose card is up or on its way: it shows no Arc name tip meanwhile.
    var row: NSView? { next ?? anchor }
    var isShown: Bool { panel != nil }

    private init() {
        // As a folder's preview does, the card goes when Cra goes to the back; and with the window it hangs from, the
        // row's or the browser window under a floating sidebar.
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if !SpaceListView.hasDebugPointer { self?.dismiss() } }
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, let closing = note.object as? NSWindow else { return }
                    let hangsFrom = { (row: NSView?) in row?.window.map { $0 === closing || $0.parent === closing } ?? false }
                    if hangsFrom(self.anchor) || hangsFrom(self.next) { self.dismiss() }
                }
            },
        ]
    }

    // MARK: Pointer

    /// The hovered row or tile changed, or the list has rested after a scroll. `row`: one whose card opens
    /// (TabHoverCard.opens); nil: the pointer left them or rests where no card opens. While a card is up it stays until the
    /// next one takes its place, a short rest later: the pointer may be crossing this row on its way to the card's
    /// buttons, which sit lower than the next row's top, and reaching the card keeps it.
    func hover(_ row: (any TabHoverCardHost)?, list: NSView) {
        guard let row else {
            if (next ?? anchor)?.cardList === list { leave() }
            return
        }
        if row === anchor, panel != nil {
            // Back on the card's own row: it stays, and no other card comes.
            cancelShow()
            closeWork?.cancel()
            return
        }
        if row === next, showWork != nil { return }
        cancelShow()
        closeWork?.cancel()
        next = row
        _ = row.readCardApp()
        let work = DispatchWorkItem { [weak self, weak row] in
            MainActor.assumeIsolated {
                guard let self, let row, self.next === row else { return }
                self.showWork = nil
                // Asked again as the rest ends: the row may have started a rename, or a drag may have begun, under a
                // pointer that never left it.
                guard row.cardPointed, row.cardOpens else { return self.leave() }
                self.show(row)
            }
        }
        showWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + TabHoverCardMotion.delay(tile: row.cardIsTile, up: panel != nil), execute: work)
    }

    /// The pointer left the rows, or rests where no card opens: a card on its way doesn't come, and one that is up goes
    /// after the grace.
    private func leave() {
        cancelShow()
        if panel != nil { scheduleClose() }
    }

    /// A row was pressed, its menu opened or it left the list: if its card is up or on its way, the card goes at once,
    /// with any other one up or on its way.
    func cancel(_ row: NSView) {
        guard row === anchor || row === next else { return }
        dismiss()
    }

    /// The card, and one on its way, go at once. `list`: only if one of their rows is in that list (the list scrolled).
    func dismiss(in list: SpaceListView? = nil) {
        if let list, anchor?.cardList !== list, next?.cardList !== list { return }
        cancelShow()
        close(animated: false)
    }

    // The background scenario's pointer stays in the list, even when the real pointer crosses the card.
    fileprivate func pointerEnteredCard() {
        guard !SpaceListView.hasDebugPointer else { return }
        cancelShow()
        closeWork?.cancel()
    }
    fileprivate func pointerLeftCard() { if !SpaceListView.hasDebugPointer { scheduleClose() } }

    private func cancelShow() {
        showWork?.cancel()
        showWork = nil
        next = nil
    }

    /// After the grace the card goes, unless the pointer is on it or back on its row. A card on its way to another row
    /// still comes.
    private func scheduleClose() {
        closeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.closeWork = nil
                if !SpaceListView.hasDebugPointer, let panel = self.panel, panel.cardFrame.contains(NSEvent.mouseLocation) { return }
                if self.anchor?.cardPointed == true { return }
                self.close(animated: true)
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + TabHoverCardMotion.closeDelay, execute: work)
    }

    /// The card that is up goes; one on its way is left alone.
    private func close(animated: Bool) {
        closeWork?.cancel()
        closeWork = nil
        tick?.cancel()
        tick = nil
        anchor = nil
        slots = []
        if let id = shown?.id { AppCardReader.forget(id) }
        shown = nil
        guard let p = panel else { return }
        panel = nil
        p.close(animated: animated)
    }

    // MARK: Card

    /// The rested row's card. A card still up for another row goes first. No window to show it in (the row left its
    /// window, or the window is closing): nothing is up or on its way.
    private func show(_ row: any TabHoverCardHost) {
        next = nil
        let replaces = panel != nil, content = row.cardContent
        close(animated: false)
        guard let list = row.cardList, let window = row.window, window.isVisible, window.takesHoverPanels, let content else { return dismiss() }
        let side = window.sidebarSide
        let id = content.id, slots = content.slots
        let p = TabHoverCardPanel(content, slots: slots, dark: SystemAppearance.shared.isDark, growsFromRight: side == .right,
                                  press: { [weak self] kind in self?.press(kind, on: id) }, openChat: { [weak self] link in self?.openChat(link) },
                                  openPart: { [weak self] part in self?.openPart(part) })
        // A floating sidebar's rows are in its own panel: the browser window under it bounds the card.
        let at = TabHoverCard.cardTopLeft(of: window.convertToScreen(row.convert(row.bounds, to: nil)), tile: row.cardIsTile,
                                          sidebar: window.convertToScreen(list.convert(list.bounds, to: nil)), right: side == .right,
                                          card: p.cardFrame.size, window: window.parent?.frame ?? window.frame)
        p.place(cardTopLeft: at)
        window.addChildWindow(p, ordered: .above)
        p.open(grows: !replaces)
        panel = p
        anchor = row
        self.slots = slots
        shown = content
        if row.readCardApp() { scheduleTick(after: 0.3) }
    }

    /// An open card follows its app: the song moves on, a chat comes in.
    private func scheduleTick(after seconds: Double = AppCardMetrics.refresh) {
        tick?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.follow() } }
        tick = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func follow() {
        guard let panel, let row = anchor, let shown, let now = row.cardContent else { return }
        // A card that took another's place under the pointer hears no exit from the one before.
        if !SpaceListView.hasDebugPointer, !row.cardPointed, !panel.cardFrame.contains(NSEvent.mouseLocation) { return scheduleClose() }
        if case .song(let new) = now.app, case .song(let old) = shown.app, new.title == old.title, new.artist == old.artist,
           now.artwork === shown.artwork {
            if now.slots != slots {
                slots = now.slots
                panel.update(slots)
            }
            self.shown = now
        } else if now.app != shown.app || now.artwork !== shown.artwork {
            // The answer goes with the card that is up (forget), and is on the new one.
            return show(row)
        }
        if row.readCardApp() { scheduleTick() }
    }

    /// A chat's row on the card: its tab comes to the front, on that chat.
    private func openChat(_ link: String) {
        guard let content = shown else { return }
        dismiss()
        content.store.selectTab(content.id, window: content.ui.windowID)
        if let script = TelegramCard.open(link) { content.ui.askPage(content.id, script) { _ in } }
    }

    /// One of the tab's things clicked: the tab opens on it, and one that was folded unfolds.
    private func openPart(_ id: UUID) {
        guard let content = shown else { return }
        dismiss()
        if content.parts.contains(where: { $0.id == id && !$0.onScreen }), content.tab.open {
            content.actions.restorePane(id)
        } else {
            content.store.selectTab(id, window: content.ui.windowID)
        }
    }

    /// A button on the card: the card goes, then the button acts, as a Previews card's link does. Pin is ⌘D's, Split the
    /// tab menu's, and Ask on Page opens ⌘F's bar on the tab, which asks while the setting is on. Split, Chat and Ask on Page act
    /// in the row's own window, as Open in Split View does, also when that window is behind the one in use: its rows
    /// still take the pointer, and the app's Add Split View and Find act on the window in use. Split reads the open tab
    /// as it is pressed, not as the card showed: a tab opened from the keyboard since, under a pointer that stayed on its
    /// row, gets Add Split View, where Open in Split View would do nothing.
    private func press(_ kind: TabHoverCard.Slot.Kind, on id: UUID) {
        guard let content = anchor?.cardContent else { return }
        let store = content.store, actions = content.actions, open = content.tab.open
        // The player's buttons leave the card up, which then follows what they did.
        let media: NowPlaying.Action? = switch kind {
        case .previous: .previous
        case .play: .togglePlayback
        case .next: .next
        default: nil
        }
        if let media {
            content.ui.nowPlaying.perform(id, media)
            return scheduleTick(after: 0.3)
        }
        dismiss()
        switch kind {
        case .pin:
            store.togglePinned(id)
            if store.isPinned(id) { AppSounds.play(.tabPinned) }
        case .favorite:
            content.tab.favorite ? store.removeFromFavorites(id) : store.addToFavorites(id)
            if !content.parts.isEmpty { AppSounds.play(.tabPinned) }
        case .recents: store.moveToRecents(id, window: content.ui.windowID)
        case .split: actions.performAction((open ? "addSplitView:" : "openInSplit:") + id.uuidString)
        case .ask: actions.performAction("find:\(id.uuidString)")
        // The chat opens beside its tab.
        case .chat: actions.performAction("openChat:\(id.uuidString)")
        case .previous, .play, .next: break
        }
    }

    /// The list's rows were synced, as a change of the open tab does: the card's buttons follow what its tab's menu would
    /// offer now, so Split View says Add Split View on a tab opened from the keyboard while the card was up, and Open in
    /// Split View on the tab that was open. A button that comes or goes (Ask on Page turned on) leaves the card as it is.
    func refresh(in list: SpaceListView) {
        guard let panel, let row = anchor, row.cardList === list, let now = row.cardContent?.slots else { return }
        guard now != slots, now.map(\.kind) == slots.map(\.kind) else { return }
        slots = now
        panel.update(now)
    }

    /// cra://debug?tabHoverCardPress=<kind>: the shown card's button pressed, as a click on it acts. False when the card
    /// has no such button, or it can't act.
    func debugPress(_ kind: String) -> Bool {
        guard let panel, let kind = TabHoverCard.Slot.Kind(rawValue: kind) else { return false }
        return panel.press(kind)
    }

    func debugOpenChat(_ index: Int) -> Bool { panel?.openRow(at: index) ?? false }

    static func color(_ i: TabHoverCardTones.Ink) -> NSColor {
        NSColor(srgbRed: i.rgb.r, green: i.rgb.g, blue: i.rgb.b, alpha: i.alpha)
    }

    /// cra://debug?tabHoverCard=<label>: "none", or the card as shown, "<w>x<h> up=<its top above its row's or tile's>
    /// site=<the line under the name|none> icon=<favicon|globe> buttons=<kind:enabled,…> help=<tip|…>", then
    /// " song=<title>/<artist>" or " chats=<name:count,…>" of the tab's app. up is cut to whole points toward 0.
    var readout: String {
        guard let panel else { return "none" }
        let card = panel.cardFrame
        let up = anchor.flatMap { r in r.window.map { card.maxY - $0.convertToScreen(r.convert(r.bounds, to: nil)).maxY } } ?? 0
        let buttons = slots.map { "\($0.kind.rawValue):\($0.enabled ? 1 : 0)" }.joined(separator: ",")
        let help = slots.map(\.help).joined(separator: "|")
        return "\(Int(card.width))x\(Int(card.height)) up=\(Int(up.rounded(.towardZero))) site=\(panel.site ?? "none") icon=\(panel.icon) buttons=\(buttons) help=\(help)\(panel.app)"
    }
}

/// The card's window: borderless and never key, a child of the row's window so it moves and hides with it.
private final class TabHoverCardPanel: HoverCardPanel {
    /// The page's icon left of the name, or the row's globe where the page has none.
    private let favicon = SidebarFaviconView(size: TabHoverCardMetrics.iconSize)
    private let tones: TabHoverCardTones
    private var buttons: [TabHoverCard.Slot.Kind: SidebarGlyphButton] = [:]
    /// The buttons' cells, placed on whole pixels by `place`.
    private var cells: [NSView] = []
    /// The site line under the name, nil where the card shows none (TabHoverCard.site).
    private(set) var site: String?
    /// What the icon shows: "favicon", or "globe" for a page with none.
    var icon: String { favicon.drawnPicture == nil ? "globe" : "favicon" }
    /// The app part, for scenarios on test pages: "", " song=…" or " chats=…".
    private(set) var app = ""
    private var chatRows: [AppCardChatRow] = []

    init(_ content: TabHoverCardContent, slots: [TabHoverCard.Slot], dark: Bool, growsFromRight: Bool,
         press: @escaping (TabHoverCard.Slot.Kind) -> Void, openChat: @escaping (String) -> Void, openPart: @escaping (UUID) -> Void) {
        tones = TabHoverCardTones(dark: dark)
        // Grow from the top corner by the sidebar.
        super.init(anchor: CGPoint(x: growsFromRight ? 1 : 0, y: 1),
                   opening: (TabHoverCardMotion.openScale, TabHoverCardMotion.openDuration),
                   closing: (TabHoverCardMotion.closeScale, TabHoverCardMotion.closeDuration),
                   onEnter: { TabHoverCardController.shared.pointerEnteredCard() },
                   onExit: { TabHoverCardController.shared.pointerLeftCard() })
        // The name in Dia 1.61's medium, two lines at most, cut at the end of the second. A label draws its text 2 pt in
        // from its frame.
        let font = NSFont.systemFont(ofSize: TabHoverCardMetrics.titleSize, weight: .medium)
        let title = NSTextField(wrappingLabelWithString: content.title)
        title.font = font
        title.textColor = Self.color(tones.title)
        title.maximumNumberOfLines = TabHoverCardMetrics.titleLines
        title.cell?.truncatesLastVisibleLine = true
        title.isSelectable = false
        let inset = TabHoverCardMetrics.titleInset - 2
        // The name starts after the icon's column, and the site under the icon.
        let textX = inset + TabHoverCardMetrics.iconColumn
        // The site under the name's last line, in the glyphs' grey (TabHoverCard.siteTop).
        site = TabHoverCard.site(url: content.url)
        let siteLabel = site.map { site in
            let label = NSTextField(labelWithString: site)
            label.font = NSFont.systemFont(ofSize: TabHoverCardMetrics.siteSize)
            label.textColor = Self.color(tones.site)
            label.lineBreakMode = .byTruncatingTail
            return label
        }
        let w = TabHoverCardMetrics.width
        let lineHeight = NSLayoutManager().defaultLineHeight(for: font)
        let lines = ceil(lineHeight * CGFloat(TabHoverCardMetrics.titleLines))
        let textFrameWidth = w - textX - inset
        let fit = NSRect(x: 0, y: 0, width: textFrameWidth, height: .greatestFiniteMagnitude)
        let titleLines = (title.cell?.cellSize(forBounds: fit).height ?? 0) > lineHeight * 1.5 ? 2 : 1
        let plain = TabHoverCard.cardHeight(titleLines: titleLines, showsSite: site != nil, lineHeight: lineHeight)
        let h: CGFloat = switch content.app {
        case .song: TabHoverCardMetrics.height
        case .chats(let chats): AppCardMetrics.height(plain: plain, chats: chats.count)
        case nil: content.parts.isEmpty ? plain : TabPartsCard.height(parts: content.parts.count, button: !slots.isEmpty)
        }
        setCardSize(NSSize(width: w, height: h))
        if let layer = card.layer {
            layer.cornerRadius = TabHoverCardMetrics.corner
            layer.cornerCurve = .continuous
            layer.backgroundColor = Self.color(tones.fill).cgColor
            layer.borderWidth = TabHoverCardMetrics.ring
            layer.borderColor = Self.color(tones.ring).cgColor
            layer.shadowColor = NSColor.black.cgColor
            layer.shadowOpacity = Float(tones.shadow)
            layer.shadowRadius = Design.Shadow.hoverCard.radius
            layer.shadowOffset = CGSize(width: 0, height: Design.Shadow.hoverCard.y)
            layer.shadowPath = CGPath(roundedRect: card.bounds, cornerWidth: TabHoverCardMetrics.corner,
                                      cornerHeight: TabHoverCardMetrics.corner, transform: nil)
        }
        if case .song(let song) = content.app {
            addSong(song, artwork: content.artwork, height: h)
        } else if content.parts.isEmpty {
            title.frame = NSRect(x: textX, y: h - TabHoverCardMetrics.titleTop - lines, width: textFrameWidth, height: lines)
            card.addSubview(title)
            if let label = siteLabel {
                let height = ceil(NSLayoutManager().defaultLineHeight(for: label.font ?? font))
                label.frame = NSRect(x: inset, y: h - TabHoverCard.siteTop(titleLines: titleLines, lineHeight: lineHeight) - height,
                                     width: w - 2 * inset, height: height)
                card.addSubview(label)
            }
        }
        if case .chats(let chats) = content.app {
            app = " chats=" + chats.map { "\($0.name):\($0.count)" }.joined(separator: ",")
            for (index, chat) in chats.enumerated() {
                let row = AppCardChatRow(chat, frame: AppCardMetrics.chatFrame(index, of: chats.count, width: w), tones: tones) { openChat(chat.link) }
                card.addSubview(row)
                chatRows.append(row)
            }
        }
        if !content.parts.isEmpty {
            app = " parts=" + content.parts.map { "\($0.title):\($0.onScreen ? "on" : "folded")" }.joined(separator: ",")
            for (index, part) in content.parts.enumerated() {
                let row = AppCardChatRow(part: part, dark: dark, frame: TabPartsCard.frame(index, height: h), tones: tones) { openPart(part.id) }
                card.addSubview(row)
                chatRows.append(row)
                guard index > 0 else { continue }
                let rule = NSView(frame: TabPartsCard.ruleFrame(over: index, height: h))
                rule.wantsLayer = true
                rule.layer?.backgroundColor = Self.color(tones.ring).cgColor
                card.addSubview(rule)
            }
        }
        // The buttons in their filled cells. The card never becomes key, so each takes the first click.
        var colors = SidebarColors()
        colors.isDark = dark
        colors.hoverFill = Self.color(tones.buttonHover)
        // The icon, beside the name and the site (TabHoverCard.iconMidY), on whole pixels once placed. The row's globe for a
        // page with no icon is in the glyphs' grey, as Dia's is; the buttons set their own tint.
        colors.textTertiary = Self.color(tones.site)
        let iconSize = TabHoverCardMetrics.iconSize
        let iconMid = TabHoverCard.iconMidY(titleLines: titleLines, lineHeight: lineHeight)
        favicon.frame = NSRect(x: TabHoverCardMetrics.titleInset, y: h - iconMid - iconSize / 2, width: iconSize, height: iconSize)
        favicon.show(content.icon, flip: content.flipIcon, colors: colors)
        // A song has its cover there.
        if !app.hasPrefix(" song"), content.parts.isEmpty { card.addSubview(favicon) }
        for (slot, cell) in zip(slots, TabHoverCard.buttonFrames(count: slots.count, width: w)) {
            let back = NSView(frame: cell)
            back.wantsLayer = true
            back.layer?.cornerRadius = TabHoverCardMetrics.buttonCorner
            back.layer?.cornerCurve = .continuous
            back.layer?.backgroundColor = Self.color(tones.buttonFill).cgColor
            let b = SidebarGlyphButton(symbol: slot.symbol, size: cell.width, height: cell.height, iconSize: TabHoverCardMetrics.glyphSize,
                                       weight: .regular, help: slot.help, colors: colors) { press(slot.kind) }
            b.takesFirstClick = true
            b.enabled = slot.enabled
            b.tint = Self.color(slot.enabled ? tones.glyph : tones.glyphOff)
            back.addSubview(b)
            card.addSubview(back)
            buttons[slot.kind] = b
            cells.append(back)
        }
    }

    /// The cover, the song and who plays it, over the player's buttons.
    private func addSong(_ song: AppCard.Song, artwork: NSImage?, height: CGFloat) {
        app = " song=\(song.title)/\(song.artist)"
        typealias M = AppCardMetrics
        let top = TabHoverCardMetrics.titleTop, x = TabHoverCardMetrics.titleInset
        let cover = NSView(frame: NSRect(x: x, y: height - top - M.artwork, width: M.artwork, height: M.artwork))
        cover.wantsLayer = true
        cover.layer?.cornerRadius = M.artworkCorner
        cover.layer?.cornerCurve = .continuous
        cover.layer?.masksToBounds = true
        cover.layer?.backgroundColor = Self.color(tones.buttonFill).cgColor
        cover.layer?.contentsGravity = .resizeAspectFill
        cover.layer?.contents = artwork
        card.addSubview(cover)
        let textX = cover.frame.maxX + M.artworkGap - SidebarText.inset
        for (string, weight, ink, midY) in [(song.title, NSFont.Weight.medium, tones.title, M.songMidY), (song.artist, .regular, tones.site, M.artistMidY)] {
            let label = NSTextField.sidebarLabel(size: TabHoverCardMetrics.titleSize, weight: weight)
            label.stringValue = string
            label.textColor = Self.color(ink)
            let tall = ceil(label.intrinsicContentSize.height)
            label.frame = NSRect(x: textX, y: height - midY - tall / 2, width: TabHoverCardMetrics.width - textX - x + SidebarText.inset, height: tall)
            card.addSubview(label)
        }
    }

    /// cra://debug?tabHoverCardChat=<n>: the nth chat, or thing in the tab, clicked.
    func openRow(at index: Int) -> Bool { chatRows.indices.contains(index) && chatRows[index].accessibilityPerformPress() }

    /// The buttons as `slots` read now: each one's glyph, tip and whether it can act, in the place it has.
    func update(_ slots: [TabHoverCard.Slot]) {
        for slot in slots {
            guard let b = buttons[slot.kind] else { continue }
            b.setSymbol(slot.symbol, iconSize: TabHoverCardMetrics.glyphSize, weight: .regular, help: slot.help)
            b.enabled = slot.enabled
            b.tint = Self.color(slot.enabled ? tones.glyph : tones.glyphOff)
        }
    }

    /// A button's action, as a click on it runs it; false when there is no such button or it can't act.
    func press(_ kind: TabHoverCard.Slot.Kind) -> Bool {
        guard let b = buttons[kind], b.enabled else { return false }
        b.action()
        return true
    }

    /// The card's top left corner at `point`, the card, its icon and its buttons on whole pixels of the screen the panel lands
    /// on (reviewing.md, "Pixel-aligned at 1x").
    override func place(cardTopLeft point: NSPoint) {
        super.place(cardTopLeft: point)
        let scale = backingScaleFactor
        func px(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        setFrameOrigin(NSPoint(x: px(frame.minX), y: px(frame.minY)))
        for v in [favicon] + cells { v.setFrameOrigin(NSPoint(x: px(v.frame.minX), y: px(v.frame.minY))) }
    }

    static func color(_ i: TabHoverCardTones.Ink) -> NSColor { TabHoverCardController.color(i) }
}
