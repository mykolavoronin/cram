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
}
