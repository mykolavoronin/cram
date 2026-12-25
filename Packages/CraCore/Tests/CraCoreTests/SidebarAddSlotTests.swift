import CoreGraphics
import CraCore
import Foundation
import Testing

/// On cards, a tab resting on another tab's row: the slot it shrinks into, and the gap under the row.
struct SidebarAddSlotTests {
    @Test func theSlotIsAsMeasured() {
        let row = CGRect(x: 25, y: 100, width: 159, height: 38)
        #expect(SidebarAddSlot.slot(in: row) == CGRect(x: 107, y: 103, width: 74, height: 32))
        #expect(SidebarAddSlot.card(in: row) == CGRect(x: 111, y: 107, width: 66, height: 24))
    }

    @Test func aNarrowOrLowRowKeepsItInside() {
        for row in [CGRect(x: 0, y: 0, width: 80, height: 38), CGRect(x: 0, y: 0, width: 200, height: 24), CGRect(x: 0, y: 0, width: 4, height: 4)] {
            let slot = SidebarAddSlot.slot(in: row), card = SidebarAddSlot.card(in: row)
            #expect(slot.width <= row.width / 2 && slot.maxX <= row.maxX)
            #expect(card.width >= 0 && card.height <= max(0, row.height))
            if row.width > 40 { #expect(slot.insetBy(dx: -0.01, dy: -0.01).contains(card)) }
        }
    }

    @Test func theGapOpensRightUnderTheRow() {
        let folder = UUID(), inside = UUID(), after = UUID()
        let rows = [SidebarDragGap.Row(item: folder, depth: 0), .init(item: inside, depth: 1), .init(item: after, depth: 0)]
        #expect(SidebarDragGap.place(under: inside, rows: rows) == .init(before: 2, depth: 1))
        #expect(SidebarDragGap.place(under: after, rows: rows) == .init(before: 3, depth: 0))
        #expect(SidebarDragGap.place(under: UUID(), rows: rows) == nil)
    }
}
