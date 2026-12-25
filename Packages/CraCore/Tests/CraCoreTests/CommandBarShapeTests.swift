import CoreGraphics
import Testing
@testable import CraCore

/// Elena, 25 Dec 2026: "everything looks good and consistent". The places to type into are one box.
struct CommandBarShapeTests {
    @Test func theBarTheChatAndTheHomePageShareOneCorner() {
        #expect(Design.Radius.field == 20)
        #expect(CommandBarShape.corners(attached: false) == (20, 20))
        #expect(ChatLook.fieldRadius == Design.Radius.field && RiseLayout.barRadius == Design.Radius.field)
    }

    @Test func theBarUnderTheToolbarKeepsArcs() {
        #expect(CommandBarShape.corners(attached: true) == (10, 12))
        #expect(CommandBarShape.rowCorner(field: false) == 6)
    }

    /// The selected row's curve runs parallel to the bar's, and is a menu row's.
    @Test func aRowFollowsTheBarsCorner() {
        #expect(CommandBarShape.rowCorner(field: true) == Design.Radius.field - CommandBarShape.rowInset)
        #expect(CommandBarShape.rowCorner(field: true) == Design.Radius.menuRow)
    }
}
