/// Whether the sidebar's rows move to their new places when the list changes: a tab opened, closed or dropped elsewhere, a
/// folder opened or closed. Otherwise they are there at once.
public enum SidebarListMotion {
    /// `built`: the list has shown its rows before, so there is something to move from. `paging`: a swipe between Spaces is
    /// under way and carries the whole list.
    public static func moves(built: Bool, onScreen: Bool, paging: Bool, reduceMotion: Bool) -> Bool {
        built && onScreen && !paging && !reduceMotion
    }
}

public extension SidebarListMotion {
    /// The rows' own move when a tab opens, closes or lands: the shared Settle spring as a curve, because rows, cards and
    /// fades run on one timing. Within 3 % of the spring at every moment (SidebarListMotionTests).
    static let duration: Double = 0.38
    static let curve: (Double, Double, Double, Double) = (0.3, 0.25, 0.2, 1)

    /// Whether the one new row of a list grows into its place on Lively: a tab just opened, at the top level. Rows that come
    /// in with a folder drop in as before, and several at once only fade.
    static func grows(newRows: Int, depth: Int, moves: Bool) -> Bool { moves && newRows == 1 && depth == 0 }
}
