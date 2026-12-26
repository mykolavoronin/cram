import CoreGraphics

/// A trackpad or mouse on the iPad. Arc Search's pointer behaviour isn't known (docs/arc-search-reference.md, C.14), so
/// this follows the Mac app where it has the gesture, and iPadOS where it doesn't.
public enum MobilePointer {
    /// What a control does under the pointer.
    public enum Hover: CaseIterable, Equatable {
        /// A small round button or the pill rises to meet the pointer, which becomes it.
        case lift
        /// A row or a tile is tinted, in place: lists don't move.
        case tint
    }

    /// Where a clicked link opens.
    public enum LinkClick: Equatable {
        /// Where the page says, as a tap does.
        case page
        /// A background tab, the page staying on screen.
        case background
        /// A new tab, shown.
        case newTab
    }

    /// ⌘-click and a middle click open a background tab and ⇧⌘-click a new one on screen, as in the Mac app. Only a
    /// link somebody clicked: a script or a form with ⌘ held goes where the page says.
    public static func click(isLink: Bool, command: Bool, shift: Bool, middle: Bool) -> LinkClick {
        guard isLink, command || middle else { return .page }
        return shift ? .newTab : .background
    }
}
