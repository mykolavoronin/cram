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

    /// A row making room for a dragged one in Dia, read off Elena's recording frame by frame: seconds, part of the way.
    @Test func rowsMoveAsDiasDo() {
        let measured: [(Double, Double)] = [(0.049, 0.55), (0.065, 0.72), (0.082, 0.84), (0.099, 0.93), (0.115, 0.98), (0.15, 1)]
        for (t, way) in measured {
            #expect(abs(SidebarMotion.progress(at: t, curve: SidebarListMotion.curve, duration: SidebarListMotion.duration) - way) < 0.03)
        }
    }

    @Test func aTabOpenedByItselfIsThereAtOnce() {
        #expect(SidebarListMotion.comesAtOnce(newRows: 1, depth: 0))
        #expect(!SidebarListMotion.comesAtOnce(newRows: 1, depth: 1))
        #expect(!SidebarListMotion.comesAtOnce(newRows: 4, depth: 0))
    }
}
