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
    /// The rows' own move when a tab opens, closes, lands or folds: Core Animation's default curve over 0.15 s, as Dia's.
    /// Measured frame by frame on Elena's recording (25 Dec 2026): rows making room under a drag, a dropped row going to
    /// its place, New sliding down for a new tab and Recents folding all run on it (SidebarListMotionTests).
    static let duration: Double = 0.15
    static let curve: (Double, Double, Double, Double) = (0.25, 0.1, 0.25, 1)

    /// Whether the one new row of a list is there at once while the rows below it make room, as Dia's: a tab just opened, at
    /// the top level. Several at once fade in, and rows that come in with a folder drop in.
    static func comesAtOnce(newRows: Int, depth: Int) -> Bool { newRows == 1 && depth == 0 }
}
