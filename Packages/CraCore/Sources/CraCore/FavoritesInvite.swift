import CoreGraphics

/// The empty dashed place after a space's first favorites that asks for one more, as Dia's (Elena, 25 Dec 2026). It has a
/// tile's size and a place in the grid until the fourth favorite, or until its card's Dismiss, which is kept with the ×
/// of Arc's empty card (`WindowPrefs.favoritesEmptyStateDismissed`). With no favorite at all, Arc's card asks instead.
public enum FavoritesInvite {
    public static let most = 3

    /// - Parameters:
    ///   - standalone: a Blank or incognito window's space, which asks for none.
    ///   - dismissed: its card, or the empty card, was closed.
    public static func shows(favorites: Int, standalone: Bool, dismissed: Bool) -> Bool {
        (1...most).contains(favorites) && !standalone && !dismissed
    }

    /// The places the grid lays out: the tiles that keep one of their own, the one a drag holds open, and the invite's.
    /// A tab dragged in takes the invite's place; a favorite dragged about leaves it alone.
    public static func places(resting: Int, dragging: Bool, bringsNew: Bool, invites: Bool) -> Int {
        resting + (dragging ? 1 : 0) + (invites && !(dragging && bringsNew) ? 1 : 0)
    }
}
