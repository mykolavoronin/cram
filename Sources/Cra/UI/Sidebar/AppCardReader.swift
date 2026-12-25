import AppKit

/// Reads what a favorite's or pinned tab's hover card shows of its app (CraCore AppCard), from the tab's own page and only
/// while the pointer is on it. The chats are forgotten as the card goes, and none is ever logged.
@MainActor
enum AppCardReader {
    /// Scenarios (cra://debug?telegramHost=): a test page's host read as Telegram's.
    static var hostsForScenarios: Set<String> = []
    private static var chats: [UUID: [AppCard.Chat]] = [:]
    private static var forgetting: [UUID: DispatchWorkItem] = [:]

    /// Whether the tab may have something of its app to show: its page plays, or is Telegram.
    static func applies(_ id: UUID, store: SidebarStore, ui: SidebarUIState) -> Bool {
        guard store.isPinned(id) || store.isFavorite(id) else { return false }
        return ui.nowPlaying.entries.contains { $0.id == id } || isTelegram(id, store)
    }

    static func read(_ id: UUID, store: SidebarStore, ui: SidebarUIState) {
        guard applies(id, store: store, ui: ui) else { return }
        ui.nowPlaying.perform(id, .readMedia)
        guard isTelegram(id, store) else { return }
        ui.askPage(id, TelegramCard.script) { answer in
            chats[id] = answer.map(TelegramCard.parse) ?? []
            // An answer nobody rested for long enough to see goes too.
            forgetting[id]?.cancel()
            let work = DispatchWorkItem { MainActor.assumeIsolated { forget(id) } }
            forgetting[id] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + AppCardMetrics.keep, execute: work)
        }
    }

    static func card(_ id: UUID, store: SidebarStore, ui: SidebarUIState) -> AppCard? {
        guard applies(id, store: store, ui: ui) else { return nil }
        if let e = ui.nowPlaying.entries.first(where: { $0.id == id }), e.call == nil,
           let song = AppCard.Song(e.media, playing: e.playing, hasPrevious: e.hasPrevious, hasNext: e.hasNext, pixels: NowPlayingArtwork.pixels) {
            return .song(song)
        }
        return chats[id].flatMap { $0.isEmpty ? nil : .chats($0) }
    }

    static func forget(_ id: UUID) {
        chats[id] = nil
        forgetting.removeValue(forKey: id)?.cancel()
    }

    private static func isTelegram(_ id: UUID, _ store: SidebarStore) -> Bool {
        store.item(id)?.tab.map { TelegramCard.isTelegram($0.url, alsoHosts: hostsForScenarios) } ?? false
    }
}

/// A chat on the card: its name, its last line and its count. A click opens it in the tab.
final class AppCardChatRow: NSView {
    private let action: () -> Void
    private let hoverFill: CGColor
    private var pressed = false

    init(_ chat: AppCard.Chat, frame: CGRect, tones: TabHoverCardTones, action: @escaping () -> Void) {
        self.action = action
        hoverFill = TabHoverCardController.color(tones.buttonFill).cgColor
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = AppCardMetrics.chatCorner
        layer?.cornerCurve = .continuous
        let count = NSTextField.sidebarLabel(size: AppCardMetrics.countSize, weight: .semibold)
        count.stringValue = chat.count
        count.alignment = .center
        count.textColor = TabHoverCardController.color(tones.title)
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = hoverFill
        pill.layer?.cornerRadius = AppCardMetrics.countHeight / 2
        let pad = AppCardMetrics.chatPad, text = ceil(count.intrinsicContentSize.width), height = AppCardMetrics.countHeight
        let wide = max(height, text + pad)
        pill.frame = NSRect(x: frame.width - pad - wide, y: (frame.height - height) / 2, width: wide, height: height)
        let countHeight = ceil(count.intrinsicContentSize.height)
        count.frame = NSRect(x: pill.frame.minX, y: pill.frame.midY - countHeight / 2, width: wide, height: countHeight)
        let room = pill.frame.minX - pad - pad
        func line(_ string: String, size: CGFloat, weight: NSFont.Weight, ink: TabHoverCardTones.Ink, midY: CGFloat) {
            let label = NSTextField.sidebarLabel(size: size, weight: weight)
            label.stringValue = string
            label.textColor = TabHoverCardController.color(ink)
            let h = ceil(label.intrinsicContentSize.height)
            label.frame = NSRect(x: pad - SidebarText.inset, y: midY - h / 2, width: max(0, room), height: h)
            addSubview(label)
        }
        let gap = chat.line.isEmpty ? 0 : AppCardMetrics.chatName * 0.65
        line(chat.name, size: AppCardMetrics.chatName, weight: .medium, ink: tones.title, midY: frame.height / 2 + gap)
        if !chat.line.isEmpty { line(chat.line, size: AppCardMetrics.chatLine, weight: .regular, ink: tones.site, midY: frame.height / 2 - gap) }
        addSubview(pill)
        addSubview(count)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityRole(.button)
        setAccessibilityLabel([chat.name, chat.line, chat.count].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    /// One of a tab's things (TabPartsCard): its icon and name over its site. One folded away is a little fainter.
    init(part: TabContent, dark: Bool, frame: CGRect, tones: TabHoverCardTones, action: @escaping () -> Void) {
        self.action = action
        hoverFill = TabHoverCardController.color(tones.buttonFill).cgColor
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = AppCardMetrics.chatCorner
        layer?.cornerCurve = .continuous
        let x = TabHoverCardMetrics.titleInset - TabHoverCardMetrics.buttonInset, side = TabHoverCardMetrics.iconSize
        let nameY = frame.height - TabPartsCard.nameMidY, lineY = frame.height - TabPartsCard.lineMidY
        let place = NSRect(x: x, y: nameY - side / 2, width: side, height: side), look = TabIcons.bare(part.id)
        if let glyph = look.glyph {
            let picture = NSImageView(frame: place)
            picture.image = glyph
            picture.imageScaling = .scaleProportionallyUpOrDown
            picture.contentTintColor = TabHoverCardController.color(tones.site)
            picture.setAccessibilityElement(false)
            addSubview(picture)
        } else {
            var colors = SidebarColors()
            colors.isDark = dark
            colors.textTertiary = TabHoverCardController.color(tones.site)
            let icon = SidebarFaviconView(size: side)
            icon.frame = place
            icon.show(look.icon, flip: look.icon != nil && look.dark == dark, colors: colors)
            addSubview(icon)
        }
        for (string, size, weight, ink, left, midY) in [
            (part.title, TabHoverCardMetrics.titleSize, NSFont.Weight.medium, tones.title, x + TabHoverCardMetrics.iconColumn, nameY),
            (part.subtitle, TabHoverCardMetrics.siteSize, .regular, tones.site, x, lineY),
        ] {
            let label = NSTextField.sidebarLabel(size: size, weight: weight)
            label.stringValue = string
            label.textColor = TabHoverCardController.color(ink)
            let h = ceil(label.intrinsicContentSize.height)
            label.frame = NSRect(x: left - SidebarText.inset, y: midY - h / 2, width: max(0, frame.width - left - x + SidebarText.inset), height: h)
            addSubview(label)
        }
        if !part.onScreen { subviews.forEach { $0.alphaValue = AppCardMetrics.foldedPart } }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityRole(.button)
        setAccessibilityLabel([part.title, part.subtitle].joined(separator: ", "))
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { layer?.backgroundColor = hoverFill }
    override func mouseExited(with event: NSEvent) { layer?.backgroundColor = nil }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override func accessibilityPerformPress() -> Bool { action(); return true }
}
