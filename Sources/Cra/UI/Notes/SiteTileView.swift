import AppKit
import CraCore

/// A tile's picture that leans under the pointer: a drawn part (PartIconView) or a site's icon (SiteTileView).
@MainActor
class LeaningPicture: NSView {
    override var isFlipped: Bool { true }

    /// The picture for a tile of Add or the new tab, fitted into `frame`; nil for a row.
    static func make(_ item: AddPaneMenu.Item, frame: NSRect, accent: NSColor) -> LeaningPicture? {
        if let icon = item.icon { return PartIconView(icon, frame: frame, accent: accent) }
        if case .site(let key) = item, let page = SiteNewPage.named(key) { return SiteTileView(page, frame: frame) }
        return nil
    }

    /// Under the pointer the picture leans and grows about its middle, from where it is, and its drawing plays once; it
    /// stays put with Reduce Motion on.
    func lean(_ leans: Bool) {
        guard !ReduceMotion.isOn, let layer else { return }
        let angle = CGFloat(leans ? AddPaneMenu.lean * .pi / 180 : 0), scale = CGFloat(leans ? AddPaneMenu.growth : 1)
        let x = (0.5 - layer.anchorPoint.x) * layer.bounds.width, y = (0.5 - layer.anchorPoint.y) * layer.bounds.height
        let up = leans ? -AddPaneMenu.rise : 0
        let turned = CGAffineTransform(translationX: -x, y: -y).concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: x, y: y + up))
        let target = CATransform3DMakeAffineTransform(turned)
        let move = CASpringAnimation(keyPath: "transform", spring: Design.Motion.quick)
        move.fromValue = NSValue(caTransform3D: layer.presentation()?.transform ?? layer.transform)
        move.toValue = NSValue(caTransform3D: target)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = target
        layer.add(move, forKey: "lean")
        CATransaction.commit()
        if leans { play() }
    }

    /// The drawing's own movement, once.
    func play() {}
}

/// A site's icon on a white card, for a tile that opens the site's own "new" page.
@MainActor
final class SiteTileView: LeaningPicture {
    /// On PartIcon's board: the card, and the icon on it.
    private static let card: CGFloat = 38, icon: CGFloat = 22
    private let picture = NSImageView()

    init(_ page: SiteNewPage, frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        let scale = min(frame.width / PartIcon.board.width, frame.height / PartIcon.board.height)
        let side = Self.card * scale, inner = Self.icon * scale
        let card = NSView(frame: NSRect(x: (frame.width - side) / 2, y: (frame.height - side) / 2, width: side, height: side))
        card.wantsLayer = true
        card.layer?.backgroundColor = .white
        card.layer?.cornerRadius = Design.Radius.tile
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 0.5
        card.layer?.borderColor = NSColor(white: CGFloat(Design.Shadow.popoverLine.white), alpha: CGFloat(Design.Shadow.popoverLine.alpha)).cgColor
        addSubview(card)
        picture.frame = NSRect(x: (side - inner) / 2, y: (side - inner) / 2, width: inner, height: inner)
        picture.imageScaling = .scaleProportionallyUpOrDown
        picture.contentTintColor = .black
        card.addSubview(picture)
        picture.image = SiteTileIcon.image(page, fetches: true) { [weak self] in
            guard let icon = SiteTileIcon.image(page, fetches: false) else { return }
            self?.picture.image = icon
        } ?? SidebarSymbols.image("globe", size: Design.TypeSize.body, weight: .regular)
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// A site's icon for its tile, or its row in Customize.
@MainActor
enum SiteTileIcon {
    /// The icon kept from the site. `fetches`: the site is one the person picked, so it may be asked for its icon; those
    /// only offered are not (SiteIconQueue's presets). `done` runs once an icon asked for has come.
    static func image(_ page: SiteNewPage, fetches: Bool, done: (() -> Void)? = nil) -> NSImage? {
        guard let app = NSApp.delegate as? AppDelegate else { return nil }
        let key = FaviconKey.sectionKey(for: page.home)
        if fetches, !app.favicons.hasOwnImage(forKey: key) {
            SiteIconLoader.shared.want(.init(url: page.home, iconKey: key, incognito: false), into: app.favicons, done: done)
        }
        return app.favicons.image(forKey: key)
    }
}
