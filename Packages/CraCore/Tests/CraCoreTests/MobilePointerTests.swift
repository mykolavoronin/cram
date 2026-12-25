import CoreGraphics
import Testing
@testable import CraCore

struct MobilePointerTests {
    /// The Mac app's clicks: ⌘ and the middle button open behind, ⇧ with either brings the tab to the front.
    @Test func modifiedClicksOpenTabs() {
        #expect(MobilePointer.click(isLink: true, command: true, shift: false, middle: false) == .background)
        #expect(MobilePointer.click(isLink: true, command: false, shift: false, middle: true) == .background)
        #expect(MobilePointer.click(isLink: true, command: true, shift: true, middle: false) == .newTab)
        #expect(MobilePointer.click(isLink: true, command: false, shift: true, middle: true) == .newTab)
    }

    /// A plain click, ⇧ alone, and anything that isn't a clicked link go where the page says.
    @Test func otherNavigationsAreThePages() {
        #expect(MobilePointer.click(isLink: true, command: false, shift: false, middle: false) == .page)
        #expect(MobilePointer.click(isLink: true, command: false, shift: true, middle: false) == .page)
        #expect(MobilePointer.click(isLink: false, command: true, shift: false, middle: false) == .page)
    }

    private func starts(x: CGFloat = 400, _ velocity: CGPoint, mode: MobileSwipeToNavigate = .fromAnywhere, touches: Int = 0,
                        scrollers: [MobileSwipe.ScrollRoom] = [], trackpad: Bool = true) -> Bool {
        MobileSwipe.pageSwipeStarts(at: x, width: 800, mode: mode, touches: touches, velocity: velocity, scrollers: scrollers,
                                    trackpad: trackpad)
    }

    /// Two fingers sideways on a trackpad go Back and Forward from the middle of the page, whichever edge setting the
    /// site has; up and down they scroll.
    @Test func aTrackpadSwipeNavigatesFromAnywhere() {
        for mode in MobileSwipeToNavigate.allCases {
            #expect(starts(CGPoint(x: 300, y: 20), mode: mode))
            #expect(starts(CGPoint(x: -300, y: 20), mode: mode))
        }
        #expect(!starts(CGPoint(x: 30, y: 300)))
    }

    /// A carousel under the pointer scrolls first, even by the screen's edge: a pointer has no edge to start from.
    @Test func whatCanScrollUnderThePointerScrollsFirst() {
        let room = [MobileSwipe.ScrollRoom(left: 200, right: 0)]
        #expect(!starts(x: 4, CGPoint(x: 300, y: 0), scrollers: room))
        #expect(starts(x: 4, CGPoint(x: -300, y: 0), scrollers: room))
    }

    /// Two fingers on the glass are still a pinch (#628): only the trackpad's scroll, which touches nothing, is let in.
    @Test func twoFingersOnTheScreenStillNeverSwipe() {
        #expect(!starts(CGPoint(x: 300, y: 0), touches: 2, trackpad: false))
        #expect(!starts(CGPoint(x: 300, y: 0), touches: 0, trackpad: false))
    }
}
