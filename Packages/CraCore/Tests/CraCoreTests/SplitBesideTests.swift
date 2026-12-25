@testable import CraCore
import Foundation
import Testing

/// Add Left, Right, Top and Bottom Split: the new pane opens right beside the focused one, where a page dropped on
/// that edge of it would go.
struct SplitBesideTests {
    let a = UUID(), b = UUID(), c = UUID()

    func beside(_ index: Int, _ side: SplitDropProposal.Side, _ ids: [UUID], _ orientation: SplitOrientation = .horizontal,
                limit: Int = SplitPaneLimit.arc, stacking: Bool = true, lines: [[UUID]]? = nil) -> SplitDropProposal.Target? {
        SplitDropProposal.beside(index, on: side, ids: ids, orientation: orientation, paneLimit: limit, stacking: stacking, lines: lines)
    }

    /// A lone page takes the side's direction, with stacking off too: it needs no stack.
    @Test func aLonePageSplitsEitherWay() {
        #expect(beside(0, .right, [a]) == .insert(.init(index: 1, orientation: .horizontal)))
        #expect(beside(0, .bottom, [a]) == .insert(.init(index: 1, orientation: .vertical)))
        #expect(beside(0, .bottom, [a], stacking: false) == .insert(.init(index: 1, orientation: .vertical)))
    }

    /// Along the split the pane goes right after the focused one, not at the end as Add Split View's does.
    @Test func alongTheSplitItGoesAfterTheFocusedPane() {
        #expect(beside(0, .right, [a, b]) == .insert(.init(index: 1, orientation: .horizontal)))
        #expect(beside(1, .right, [a, b]) == .insert(.init(index: 2, orientation: .horizontal)))
        #expect(beside(0, .bottom, [a, b], .vertical) == .insert(.init(index: 1, orientation: .vertical)))
    }

    /// Across it the pane is stacked with the focused one; a split that can't stack takes none.
    @Test func acrossTheSplitItStacks() {
        #expect(beside(1, .bottom, [a, b]) == .stack(.init(index: 1, after: true)))
        #expect(beside(0, .right, [a, b], .vertical) == .stack(.init(index: 0, after: true)))
        #expect(beside(1, .bottom, [a, b], stacking: false) == nil)
    }

    /// Beside a stacked pane the new one gets a line of its own, after the whole stack.
    @Test func besideAStackItOpensALine() {
        let ids = [a, c, b], lines = [[a, c], [b]]
        for i in 0...1 { #expect(beside(i, .right, ids, lines: lines) == .insert(.init(index: 2, orientation: .horizontal))) }
        #expect(beside(2, .right, ids, lines: lines) == .insert(.init(index: 3, orientation: .horizontal)))
        #expect(beside(1, .bottom, ids, lines: lines) == .stack(.init(index: 1, after: true)))
    }

    /// Add Left Split and Add Top Split, as Arc's command bar has them: the same places on the pane's other side.
    @Test func leftAndTopGoBeforeTheFocusedPane() {
        #expect(beside(0, .left, [a]) == .insert(.init(index: 0, orientation: .horizontal)))
        #expect(beside(0, .top, [a], stacking: false) == .insert(.init(index: 0, orientation: .vertical)))
        #expect(beside(1, .left, [a, b]) == .insert(.init(index: 1, orientation: .horizontal)))
        #expect(beside(1, .top, [a, b], .vertical) == .insert(.init(index: 1, orientation: .vertical)))
        #expect(beside(1, .top, [a, b]) == .stack(.init(index: 1, after: false)))
        #expect(beside(0, .left, [a, b], .vertical) == .stack(.init(index: 0, after: false)))
        #expect(beside(1, .top, [a, b], stacking: false) == nil)
        #expect(beside(0, .left, [a, b], limit: 2) == nil)
        let ids = [a, c, b], lines = [[a, c], [b]]
        for i in 0...1 { #expect(beside(i, .left, ids, lines: lines) == .insert(.init(index: 0, orientation: .horizontal))) }
        #expect(beside(2, .left, ids, lines: lines) == .insert(.init(index: 2, orientation: .horizontal)))
    }

    @Test func aFullSplitOrNoPaneTakesNone() {
        #expect(beside(0, .right, [a, b], limit: 2) == nil)
        #expect(beside(0, .bottom, [a, b], limit: 2) == nil)
        #expect(beside(3, .right, [a, b]) == nil)
    }

    /// A page's text field uses ⇧⌘↑ and ⇧⌘↓ to select to its start and end, so the page gets them first.
    @Test func pagesGetTheKeysFirst() {
        #expect(ShortcutPriority.defaultPriority(for: "addRightSplit") == .preferWebsites)
        #expect(ShortcutPriority.defaultPriority(for: "addBottomSplit") == .preferWebsites)
    }
}
