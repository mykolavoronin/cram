import CraCore
import Testing

/// The sidebar's rows on their way to new places. With Reduce Motion on only a folder's rows stood still: a tab opened,
/// closed or dropped still slid the list (design system audit, 21 Dec 2026).
struct SidebarListMotionTests {
    @Test func rowsStandStillWithReduceMotionOn() {
        #expect(SidebarListMotion.moves(built: true, onScreen: true, paging: false, reduceMotion: false))
        #expect(!SidebarListMotion.moves(built: true, onScreen: true, paging: false, reduceMotion: true))
    }

    @Test func aListNotYetShownOrBeingSwipedDoesNotMoveItsRows() {
        #expect(!SidebarListMotion.moves(built: false, onScreen: true, paging: false, reduceMotion: false))
        #expect(!SidebarListMotion.moves(built: true, onScreen: false, paging: false, reduceMotion: false))
        #expect(!SidebarListMotion.moves(built: true, onScreen: true, paging: true, reduceMotion: false))
    }

    /// The rows' curve is the shared Settle spring, near enough to share a timing with what springs.
    @Test func theCurveIsSettle() {
        let d = SidebarListMotion.duration
        for i in 1...38 {
            let t = d * Double(i) / 38
            #expect(abs(SidebarMotion.progress(at: t, curve: SidebarListMotion.curve, duration: d) - Design.Motion.settle.value(at: t)) < 0.03)
        }
    }

    @Test func onlyATabOpenedByItselfGrows() {
        #expect(SidebarListMotion.grows(newRows: 1, depth: 0, moves: true))
        #expect(!SidebarListMotion.grows(newRows: 1, depth: 0, moves: false))
        #expect(!SidebarListMotion.grows(newRows: 1, depth: 1, moves: true))
        #expect(!SidebarListMotion.grows(newRows: 4, depth: 0, moves: true))
    }
}
