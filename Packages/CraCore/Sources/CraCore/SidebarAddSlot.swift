import CoreGraphics
import Foundation

/// On cards, a tab resting on another tab's row offers to go into that tab (Dia 1.6x, measured on Elena's recording of 25 Dec
/// 2026 at 60 fps and 2x; Arc splits the row in halves instead). The dragged tab leaves the pointer and shrinks into a slot at the
/// row's right end in about 0.12 s, the row lights up at 60 % of the open tab's fill, and the gap under it says "Drop to Add".
/// Let go, the row takes the open tab's look, the slot fades in 0.1 s and the gap closes.
public enum SidebarAddSlot {
    /// The slot in a 159 x 38 pt row: 74 x 32, 3 pt in from the row's edge.
    public static let width: CGFloat = 74, inset: CGFloat = 3
    /// The most of a narrow row it takes.
    public static let most: CGFloat = 0.5
    /// The small tab in it: 65.5 x 24.
    public static let cardInset: CGFloat = 4, cardHeight: CGFloat = 24
    public static let icon: CGFloat = 11, iconLeading: CGFloat = 5, titleGap: CGFloat = 4, textSize: CGFloat = 10
    /// Of the open tab's fill, on the row; the slot's and the hint's ink.
    public static let rowFill: CGFloat = 0.6, slotInk: CGFloat = 0.1, hintInk: CGFloat = 0.45
    public static let fly: Double = 0.12, fade: Double = 0.1

    /// The slot in the row's fill `row`, whichever way its y runs.
    public static func slot(in row: CGRect) -> CGRect {
        let w = min(width, row.width * most)
        return CGRect(x: row.maxX - inset - w, y: row.minY + inset, width: w, height: max(0, row.height - 2 * inset))
    }

    /// The small tab in the row's fill `row`.
    public static func card(in row: CGRect) -> CGRect {
        let slot = slot(in: row), h = min(cardHeight, slot.height)
        return CGRect(x: slot.minX + cardInset, y: slot.midY - h / 2, width: max(0, slot.width - 2 * cardInset), height: h)
    }
}

extension SidebarDragGap {
    /// The gap while a drop goes into `tab`, a tab or a split: right under its row, at its level. nil when it isn't listed.
    public static func place(under tab: UUID, rows: [Row]) -> Place? {
        guard let r = rows.firstIndex(where: { $0.item == tab }) else { return nil }
        return Place(before: block(of: r, rows: rows).upperBound, depth: rows[r].depth ?? 0)
    }
}
