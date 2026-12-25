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
}
