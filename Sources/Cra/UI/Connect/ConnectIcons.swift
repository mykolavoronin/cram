import AppKit

/// A connected app's icon: its site's, once Cram has it, and until then a glyph in the app's colour.
@MainActor
enum ConnectIcons {
    static func icon(_ app: ConnectedApp.ID) -> NSImage {
        let address = ConnectedApp.app(app).address
        if let own = (NSApp.delegate as? AppDelegate)?.favicons.image(for: address) { return own }
        let symbol = app.symbol, side = ConnectPage.cardSide
        let look = NSImage.SymbolConfiguration(pointSize: side / 2, weight: .semibold).applying(.init(paletteColors: [NSColor(hex: symbol.color)]))
        guard let glyph = NSImage(systemSymbolName: symbol.name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return NSImage() }
        // In a square, or a card would stretch it.
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { square in
            let scale = min(1, side / max(glyph.size.width, glyph.size.height, 1))
            let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
            glyph.draw(in: NSRect(x: square.midX - size.width / 2, y: square.midY - size.height / 2, width: size.width, height: size.height))
            return true
        }
    }

    static func card(_ app: ConnectedApp.ID, side: CGFloat) -> NSImage {
        let icon = icon(app)
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            TabIcons.drawCard(icon, in: rect)
            return true
        }
    }

    /// Asks a connected app's site for its icon; one that isn't connected is asked for nothing.
    static func want(_ app: ConnectedApp.ID, done: @escaping () -> Void) {
        guard let favicons = (NSApp.delegate as? AppDelegate)?.favicons, !TidyTabsService.fakeModel else { return }
        let address = ConnectedApp.app(app).address
        guard favicons.image(for: address) == nil else { return }
        SiteIconLoader.shared.want(.init(url: address, iconKey: FaviconKey.sectionKey(for: address), visible: true, incognito: false), into: favicons, done: done)
    }
}
