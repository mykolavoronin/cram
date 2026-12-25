import CoreGraphics
import CraCore
import Foundation
import Testing

/// A divider dragged past a pane folds it, and dragged back unfolds it (after Dia's).
struct SplitDividerDragTests {
    let a = UUID(), b = UUID(), c = UUID()

    /// Three panes of 400 pt with gaps of 10.
    private func drag(_ index: Int, ids: [UUID]? = nil, orientation: SplitOrientation = .horizontal) -> SplitDividerDrag? {
        let ids = ids ?? [a, b, c]
        let length = CGFloat(ids.count) * 400 + CGFloat(ids.count - 1) * 10
        var layout = SplitPaneLayout(panes: ids.map { .init(id: $0, factor: 1) }, orientation: orientation,
                                     containerSize: orientation == .horizontal ? CGSize(width: length, height: 800) : CGSize(width: 800, height: length))
        layout.minimumPaneLength = 180
        return SplitDividerDrag(layout: layout, index: index)
    }

    private func lengths(_ drag: SplitDividerDrag, at delta: CGFloat, shown: Int, of total: CGFloat = 1220) -> [UUID: CGFloat] {
        drag.factors(at: delta).factors.mapValues { ($0 * (total - 10 * CGFloat(shown - 1))).rounded() }
    }

    @Test func aPaneStandsAtItsMinimumWhileThePointerCrossesIt() throws {
        var drag = try #require(drag(0))
        #expect(drag.move(to: 100) == nil)
        #expect(lengths(drag, at: 100, shown: 3) == [a: 500, b: 300, c: 400])
        #expect(drag.nears(100) == nil)
        #expect(drag.move(to: 300) == nil)
        #expect(lengths(drag, at: 300, shown: 3) == [a: 620, b: 180, c: 400])
        #expect(drag.nears(300) == b)
        #expect(drag.folded.isEmpty)
    }

    @Test func pastItsFarSideItFoldsAndTheDragGoesOnWithTheNext() throws {
        var drag = try #require(drag(0))
        #expect(drag.move(to: 410) == .fold(b))
        #expect(drag.move(to: 410) == nil)
        #expect(drag.divider == 0)
        // The dragged pane has its room at once, and the divider is under the pointer.
        #expect(lengths(drag, at: 410, shown: 2) == [a: 810, c: 400])
        #expect(lengths(drag, at: 510, shown: 2) == [a: 910, c: 300])
        #expect(drag.move(to: 820) == .fold(c))
        #expect(drag.divider == nil)
        #expect(drag.folded == [b, c])
        #expect(lengths(drag, at: 820, shown: 1) == [a: 1220])
    }

    @Test func draggedBackItUnfoldsWhereItsMinimumFitsAgain() throws {
        var drag = try #require(drag(0))
        #expect(drag.move(to: 420) == .fold(b))
        // The others keep still until then.
        #expect(drag.move(to: 300) == nil)
        #expect(lengths(drag, at: 300, shown: 2) == [a: 810, c: 400])
        #expect(drag.move(to: 220) == .unfold(b))
        #expect(drag.move(to: 220) == nil)
        #expect(drag.folded.isEmpty)
        #expect(lengths(drag, at: 220, shown: 3) == [a: 620, b: 180, c: 400])
        // And the drag goes on, the other way too.
        #expect(lengths(drag, at: -100, shown: 3) == [a: 300, b: 500, c: 400])
    }

    @Test func theOtherWayItFoldsThePanesBefore() throws {
        var drag = try #require(drag(1))
        #expect(drag.move(to: -410) == .fold(b))
        #expect(drag.divider == 0)
        #expect(lengths(drag, at: -410, shown: 2) == [a: 400, c: 810])
        #expect(drag.move(to: -820) == .fold(a))
        #expect(drag.divider == nil)
        #expect(drag.move(to: -600) == .unfold(a))
        #expect(drag.move(to: -200) == .unfold(b))
    }

    @Test func aQuickDragPassesSeveralOneAtATime() throws {
        var drag = try #require(drag(0))
        var changes: [SplitDividerDrag.Change] = []
        while let change = drag.move(to: 900) { changes.append(change) }
        #expect(changes == [.fold(b), .fold(c)])
        changes = []
        while let change = drag.move(to: 0) { changes.append(change) }
        #expect(changes == [.unfold(c), .unfold(b)])
    }

    @Test func stackedPanesFoldTheSameWay() throws {
        var drag = try #require(drag(0, ids: [a, b], orientation: .vertical))
        #expect(drag.move(to: 300) == nil)
        #expect(drag.move(to: 410) == .fold(b))
    }

    @Test func aDividerThatIsNotThereIsNoDrag() {
        #expect(drag(2) == nil)
        #expect(drag(0, ids: [a]) == nil)
    }
}
