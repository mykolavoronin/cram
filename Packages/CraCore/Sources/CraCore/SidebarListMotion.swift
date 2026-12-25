/// Whether the sidebar's rows move to their new places when the list changes: a tab opened, closed or dropped elsewhere, a
/// folder opened or closed. Otherwise they are there at once.
public enum SidebarListMotion {
    /// `built`: the list has shown its rows before, so there is something to move from. `paging`: a swipe between Spaces is
    /// under way and carries the whole list.
    public static func moves(built: Bool, onScreen: Bool, paging: Bool, reduceMotion: Bool) -> Bool {
        built && onScreen && !paging && !reduceMotion
    }
}
