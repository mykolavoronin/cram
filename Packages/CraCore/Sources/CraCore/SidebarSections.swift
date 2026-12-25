import CoreGraphics

/// The names over a space's two lists, "Pinned" and "Recents", as Dia has them (Elena, 25 Dec 2026), where Arc draws a
/// line. Pinned is Arc's: nothing pinned takes no room and has no name, and the name comes and goes with the first and
/// the last pinned item. A drop above the Recents tabs pins, the name itself included.
public enum SidebarSections {
    /// Which names show.
    /// - Parameters:
    ///   - on: Settings ▸ Design ▸ "Name the sidebar’s sections".
    ///   - pinned: the space has something pinned, also while Pinned is folded.
    ///   - recents: the space has other tabs.
    ///   - blank: a Blank Window, whose sidebar is its tabs only.
    public static func names(on: Bool, pinned: Bool, recents: Bool, blank: Bool) -> (pinned: Bool, recents: Bool) {
        on && !blank ? (pinned, recents) : (false, false)
    }

    /// The rows a list draws: all of them, or folded only the one that is open or holds the open tab, as Dia's Recents.
    public static func listed<ID: Equatable>(_ rows: [ID], openRow: ID?, folded: Bool) -> [ID] {
        folded ? rows.filter { $0 == openRow } : rows
    }

    /// Whether New Tab has its row. Folded, Recents is down to the open tab and New goes with the rest, to a + beside Clear
    /// (Elena's recording of Dia, 25 Dec 2026, 33.9 s); ⌘T's bar still lights the row while it is open.
    public static func newTabHasRow(folded: Bool, barOpen: Bool) -> Bool { !folded || barOpen }

    /// Whether that + shows: as long as Recents is folded, wherever the pointer is, where Clear waits for it (Elena's
    /// recording of Dia, 25 Dec 2026, 18.50). Not on a Library ▸ Spaces card, which has no New Tab.
    public static func plusShows(named: Bool, folded: Bool, onSpacesCard: Bool) -> Bool { named && folded && !onSpacesCard }

    /// Room for a name: its own line, and more above it when a list ends there.
    public static let height: CGFloat = 28
    public static let heightAfterList: CGFloat = 36
    /// The name's middle, from the bottom of that room.
    public static let nameFromBottom: CGFloat = 13

    public static func height(afterList: Bool) -> CGFloat { afterList ? heightAfterList : height }

    /// Whether a drop on no row, at `y`, pins. With Arc's line the middle between the lists decides. With a name, all of
    /// its room pins: what is let go over "Recents" is above the tabs it names.
    /// - Parameters:
    ///   - pinnedBottom: where the pinned list ends.
    ///   - recentsTop: where the list under the line or the name starts.
    public static func pins(y: CGFloat, pinnedBottom: CGFloat, recentsTop: CGFloat, named: Bool) -> Bool {
        y < (named ? recentsTop : (pinnedBottom + recentsTop) / 2)
    }

    /// Where in Pinned a drop on no row goes: first above its first row (on its name), else last.
    public static func pinnedIndex(y: CGFloat, firstRowTop: CGFloat?, count: Int) -> Int {
        guard let firstRowTop, y >= firstRowTop else { return 0 }
        return count
    }
}
