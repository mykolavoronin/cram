import AppKit
import CraCore
import SwiftUI

/// The icons of what a tab holds, on small white cards: in its pill, on a folded pane's picture, in its row and its card.
@MainActor
enum TabIcons {
    /// A site's icon, or the glyph of a note, an easel or a chat in the card's ink. nil until the site's icon is on hand.
    static func icon(_ id: UUID) -> NSImage? {
        guard let app = NSApp.delegate as? AppDelegate, let tab = app.store.item(id)?.tab else { return nil }
        if let glyph = SpaceListView.nativeGlyph(tab) { return inked(glyph) }
        return app.favicons.image(forKey: tab.iconKey)
    }

    /// The icon picked for the whole tab; nil when none is.
    static func own(_ icon: SpaceIcon) -> NSImage? {
        SpaceMenuIcon.image(emoji: icon.emoji, symbol: icon.symbol)
    }

    private static var inks: [ObjectIdentifier: (glyph: NSImage, image: NSImage)] = [:]

    /// A template in ink that reads on a white card, the same image for the same glyph.
    private static func inked(_ glyph: NSImage) -> NSImage {
        guard glyph.isTemplate else { return glyph }
        if let kept = inks[ObjectIdentifier(glyph)] { return kept.image }
        let ink = Design.Ink.text(.primary, light: true)
        let image = NSImage(size: glyph.size, flipped: false) { rect in
            glyph.draw(in: rect)
            NSColor(white: ink.white, alpha: ink.alpha).set()
            rect.fill(using: .sourceIn)
            return true
        }
        inks[ObjectIdentifier(glyph)] = (glyph, image)
        return image
    }

    /// `icon` on its card, in the drawing going on.
    static func drawCard(_ icon: NSImage?, in rect: NSRect, iconShare: CGFloat = TabPill.icon / TabPill.card) {
        let radius = rect.width * TabPill.cardRadius / TabPill.card
        let card = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: radius).path(in: rect.insetBy(dx: 0.5, dy: 0.5)).cgPath)
        NSColor.white.setFill()
        card.fill()
        let inset = rect.width * (1 - iconShare) / 2
        icon?.draw(in: rect.insetBy(dx: inset, dy: inset))
        NSColor.black.withAlphaComponent(PanePicture.edge).setStroke()
        card.lineWidth = 0.5
        card.stroke()
    }

    private static var rowStacks: [[ObjectIdentifier?]: (icons: [NSImage?], image: NSImage)] = [:]

    /// A tab of several things in its sidebar row (TabStack): leaning cards, a blank one for a thing whose icon isn't on
    /// hand. nil while none is.
    static func rowStack(_ contents: [TabContent]) -> NSImage? {
        let icons = contents.prefix(TabPill.icons).map { icon($0.id) }
        guard icons.contains(where: { $0 != nil }) else { return nil }
        let key = icons.map { $0.map(ObjectIdentifier.init) }
        if let kept = rowStacks[key] { return kept.image }
        let image = NSImage(size: TabStack.size, flipped: false) { _ in
            for (icon, place) in zip(icons, TabStack.places(icons.count)).reversed() {
                NSGraphicsContext.saveGraphicsState()
                let turn = NSAffineTransform()
                turn.translateX(by: place.center.x, yBy: place.center.y)
                turn.rotate(byDegrees: place.lean)
                turn.concat()
                drawCard(icon, in: NSRect(x: -place.side / 2, y: -place.side / 2, width: place.side, height: place.side), iconShare: TabStack.icon / TabStack.card)
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        if rowStacks.count > 200 { rowStacks = [:] }
        rowStacks[key] = (icons, image)
        return image
    }

    private static var stacks: [[ObjectIdentifier]: (icons: [NSImage], image: NSImage)] = [:]

    /// In a favicon's room: the front card, the next ones showing behind its right edge. The same image for the same icons.
    static func stack(_ contents: [TabContent]) -> NSImage? {
        let icons = contents.compactMap { icon($0.id) }
        guard !icons.isEmpty else { return nil }
        let key = icons.map(ObjectIdentifier.init)
        if let kept = stacks[key] { return kept.image }
        let side = CraMetrics.favicon, step: CGFloat = 1.5, card = side - step * CGFloat(icons.count - 1)
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            for (index, icon) in icons.enumerated().reversed() {
                let shrink = CGFloat(index) * step
                drawCard(icon, in: NSRect(x: rect.minX + 2 * shrink, y: rect.midY - card / 2 + shrink / 2, width: card - shrink, height: card - shrink))
            }
            return true
        }
        if stacks.count > 200 { stacks = [:] }
        stacks[key] = (icons, image)
        return image
    }
}
