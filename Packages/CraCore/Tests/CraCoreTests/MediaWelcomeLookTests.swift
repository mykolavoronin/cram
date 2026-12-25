import CoreGraphics
import CraCore
import Testing

/// Library ▸ Media's introduction is a quiet card in the Library's own shapes (Elena, 25 Dec 2026).
struct MediaWelcomeLookTests {
    @Test func theCardKeepsARowsRoomAtItsSides() {
        #expect(MediaWelcomeLook.width(in: 304) == 288)
        #expect(MediaWelcomeLook.width(in: 207) == 191)
        #expect(MediaWelcomeLook.width(in: 500) == 288)
        #expect(MediaWelcomeLook.width(in: 10) == 0)
    }

    /// On a dark space the card shows on the sidebar, and the button on the card (seen running, 25 Dec 2026).
    @Test func theCardAndItsButtonShowOnADarkSpace() {
        #expect(MediaWelcomeLook.cardWhiteDark > TabLook.rowHover(dark: true, ground: 0.2).alpha)
        #expect(TabLook.openWhiteDark >= 1.5 * MediaWelcomeLook.cardWhiteDark)
    }
}
