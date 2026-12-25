import CoreGraphics

/// What a new tab can be besides a page, in tiles at the foot of ⌘T's bar until something is typed (not in Arc, after
/// Dia's new tab, which has them under its box). Add's own tiles (`AddPaneMenu`), so what its "…" hides is gone here too.
public enum NewTabTiles {
    /// The bar's own box opens a page, so that tile stays out. One alone looks lost: then none show.
    public static func tiles(hidden: [String], incognito: Bool, hasAction: (String) -> Bool = { _ in false }) -> [AddPaneMenu.Row] {
        let tiles = AddPaneMenu.tiles(hidden: hidden, incognito: incognito, hasAction: hasAction).filter { $0.item != .page }
        return tiles.count > 1 ? tiles : []
    }

    /// Whether ⌘T's bar has them at all: the bar that makes a new tab, in the middle of a window with the Add button on.
    /// `room`: from the bar's top to the window's bottom edge; `bar`: the tallest bar without them.
    public static func fits(addButton: Bool, newTab: Bool, centred: Bool, room: Double, bar: Double) -> Bool {
        addButton && newTab && centred && bar + Double(height) + margin <= room
    }

    /// Whether they show now: with nothing typed, in no scope, and without the notice that takes the bar's foot.
    public static func shows(typed: String, scoped: Bool, notice: Bool) -> Bool {
        typed.isEmpty && !scoped && !notice
    }

    // MARK: Layout, in points

    /// Above and below the tiles in their strip.
    public static let inset: CGFloat = 8
    public static let height = AddPaneMenu.tile.height + 2 * inset
    /// Kept free between the bar and the window's bottom edge.
    static let margin: Double = 12

    /// The tiles' frames in a strip `width` wide, y down, in the middle.
    public static func frames(count: Int, width: CGFloat) -> [CGRect] {
        let tile = AddPaneMenu.tile, left = ((width - CGFloat(count) * tile.width) / 2).rounded()
        return (0..<count).map { CGRect(x: left + CGFloat($0) * tile.width, y: inset, width: tile.width, height: tile.height) }
    }
}
