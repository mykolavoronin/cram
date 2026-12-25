import CoreGraphics

/// What a new tab can be besides a page, in tiles under the home page's box and at the foot of ⌘T's bar, until something
/// is typed (not in Arc, after Dia's new tab). Add's own tiles (`AddPaneMenu`), in the order picked in its Customize.
public enum NewTabTiles {
    /// The bar's own box opens a page, so that tile stays out. One alone looks lost: then none show.
    public static func tiles(order: [String]? = nil, hidden: [String], incognito: Bool, hasAction: (String) -> Bool = { _ in false }) -> [AddPaneMenu.Row] {
        let tiles = AddPaneMenu.tiles(order: order, hidden: hidden, incognito: incognito, hasAction: hasAction).filter { $0.item != .page }
        return tiles.count > 1 ? tiles : []
    }

    /// Whether ⌘T's bar has them at all: the bar that makes a new tab, in the middle of a window with the Add button on.
    /// `width`: the bar's; `room`: from the bar's top to the window's bottom edge; `bar`: the tallest bar without them.
    public static func fits(count: Int, addButton: Bool, newTab: Bool, centred: Bool, width: Double, room: Double, bar: Double) -> Bool {
        addButton && newTab && !frames(count: count, width: CGFloat(width)).isEmpty && centred && bar + Double(height) + margin <= room
    }

    /// Whether they show now: with nothing typed, in no scope, and without the notice that takes the bar's foot.
    public static func shows(typed: String, scoped: Bool, notice: Bool) -> Bool {
        typed.isEmpty && !scoped && !notice
    }

    // MARK: Layout, in points (Dia's new tab, measured on Elena's screenshot of 25 Dec 2026, 2 px to a point)

    /// A tile's shade, its picture a fifth larger than in Add's menu, and the middle of its name.
    public static let tile = CGSize(width: 96, height: 98), scale: CGFloat = 1.2, pictureTop: CGFloat = 6, nameMiddle: CGFloat = 83
    /// From one tile's middle to the next.
    public static let pitch: CGFloat = 123
    /// The strip in ⌘T's bar: the tiles with room above and below.
    public static let inset: CGFloat = 8
    public static let height = tile.height + 2 * inset
    /// Kept free between the bar and the window's bottom edge.
    static let margin: Double = 12
    /// On the home page: from the box to the tiles, and from the tiles to what is under them.
    public static let underBox: CGFloat = 32, under: CGFloat = 26
    /// The page's foot, where its tip and corner button are.
    static let foot: CGFloat = 60

    /// The tiles' frames in the middle of `width`, y down, their top at `top`: closer together where Dia's distance
    /// doesn't fit, and none where they would overlap. Of more than five, as many as fit.
    public static func frames(count: Int, width: CGFloat, top: CGFloat = 0) -> [CGRect] {
        guard count > 0 else { return [] }
        let count = count > 5 ? min(count, max(5, Int((width - 32) / tile.width))) : count
        let step = min(pitch, ((width - 32) / CGFloat(count)).rounded(.down))
        guard step >= tile.width else { return [] }
        let first = (width - CGFloat(count - 1) * step - tile.width) / 2
        return (0..<count).map { CGRect(x: (first + CGFloat($0) * step).rounded(), y: top, width: tile.width, height: tile.height) }
    }

    /// The tiles under the home page's resting box in a card `width` by `height`. The sites someone added come first:
    /// none where a row of them (`sites`) would no longer fit under the tiles.
    public static func pageFrames(count: Int, box: CGRect, width: CGFloat, height: CGFloat, sites: Bool) -> [CGRect] {
        let top = box.maxY + underBox
        let below = sites ? under + RiseLayout.siteSize.height + 16 : foot
        guard top + tile.height + below <= height else { return [] }
        return frames(count: count, width: width, top: top)
    }

    /// How much lower the sites stand with the tiles over them.
    public static let sitesDrop = underBox + tile.height + under - RiseLayout.barToSites
}
