import CoreGraphics

/// When a space's list builds its rows, and when it only notes that it is out of date (`SpaceListView.stale`).
public enum SidebarListSync {
    /// - Parameters:
    ///   - pagerVisible: the space is the one shown, or beside it (SpacePagerWindow.visiblePages).
    ///   - hidden: the list, or a view it is in, is hidden.
    ///   - synced: it has had its rows once.
    ///   - windowVisible: whether its window is on screen; nil without a window.
    public static func now(pagerVisible: Bool, hidden: Bool, synced: Bool, windowVisible: Bool?, width: CGFloat) -> Bool {
        guard pagerVisible, !hidden else { return false }
        guard let windowVisible else { return !synced }
        if windowVisible { return true }
        // A list in a window off screen waits with its changes (#1077), but never with its first rows: a launch behind
        // another app could miss the window coming on screen, and the sidebar stayed empty until the space was
        // switched (25 Dec 2026). It waits for its width only, so the rows are made once; its layout asks again.
        return !synced && width > 0
    }
}
