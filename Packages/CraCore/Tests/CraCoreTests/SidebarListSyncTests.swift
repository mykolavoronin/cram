import CraCore
import Testing

struct SidebarListSyncTests {
    private func now(pagerVisible: Bool = true, hidden: Bool = false, synced: Bool = false, windowVisible: Bool? = false, width: Double = 240) -> Bool {
        SidebarListSync.now(pagerVisible: pagerVisible, hidden: hidden, synced: synced, windowVisible: windowVisible, width: width)
    }

    /// A launch behind another app: the first rows don't wait for the window to be seen coming on screen.
    @Test(.bug(id: "crash-sidebar-empty-after-relaunch"))
    func theFirstRowsDontWaitForTheWindow() {
        #expect(now())
        #expect(!now(width: 0), "without a width the rows would be made twice")
        #expect(now(windowVisible: true, width: 0))
    }

    /// Later changes in a window off screen wait until it shows (#1077).
    @Test func changesWaitWhileTheWindowIsOffScreen() {
        #expect(!now(synced: true))
        #expect(now(synced: true, windowVisible: true))
        #expect(!now(synced: true, windowVisible: nil))
        #expect(now(windowVisible: nil, width: 0))
    }

    @Test func aHiddenListOrAFarSpaceWaits() {
        #expect(!now(pagerVisible: false, windowVisible: true))
        #expect(!now(hidden: true, windowVisible: true))
    }
}
