import Foundation

/// The bar across the top of a page's card (its address and buttons), alone or in each pane of a split.
public enum PaneBar {
    /// Arc 1.177, offline, a two-pane split with the toolbar on, captured at 2x (16 Dec 2026, #1829): each pane's
    /// bar is 64 px from the card's top edge to its page, 32 pt, the same as the bar over a page shown alone
    /// (Arc 1.170: 64 px). Its buttons sit on the bar's middle line, 4 pt from its top.
    public static let height: Double = 32
    /// Arc's developer-mode bar is taller (Arc 1.170 at 2x: 80 px against 64).
    public static let developerHeight: Double = 40

    /// With the Add button on, the bar of a pane that has neither the focus nor the pointer draws its ink this strong, so
    /// one look says which pane is in use (after Dia's; Arc only takes some buttons away).
    public static let quietInk: Double = 0.45
    public static func ink(inSplit: Bool, focused: Bool, hovered: Bool, addButton: Bool) -> Double {
        inSplit && addButton && !focused && !hovered ? quietInk : 1
    }

    /// In a split pane narrower than this, "…" stands for the buttons at the bar's end, as Dia's does with four or five panes.
    public static let foldsEndBelow: Double = 300
    public static func foldsEnd(width: Double, inSplit: Bool, addButton: Bool) -> Bool {
        inSplit && addButton && width > 0 && width < foldsEndBelow
    }
}
