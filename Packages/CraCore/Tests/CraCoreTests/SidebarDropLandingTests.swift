import CoreGraphics
import CraCore
import Testing

/// A dropped row or favorite comes into its place from under the pointer (Elena, 25 Dec 2026).
struct SidebarDropLandingTests {
    let row = CGRect(x: 8, y: 200, width: 224, height: 40)
    let tile = CGRect(x: 8, y: 20, width: 70, height: 48)

    @Test func aRowComesFromWhereItsPictureWas() {
        let picture = CGRect(x: 20, y: 231, width: 224, height: 38)
        #expect(SidebarDropLanding.of(picture: picture, place: row, reduceMotion: false) == .travel(dx: 12, dy: 30))
    }

    @Test func letGoOnItsPlaceOrWithReduceMotionItIsThere() {
        #expect(SidebarDropLanding.of(picture: row, place: row, reduceMotion: false) == nil)
        #expect(SidebarDropLanding.of(picture: row.offsetBy(dx: 0, dy: 90), place: row, reduceMotion: true) == nil)
        #expect(SidebarDropLanding.of(picture: tile, place: row, reduceMotion: true) == nil)
        #expect(SidebarDropLanding.of(picture: .zero, place: row, reduceMotion: false) == nil)
    }

    /// A tab let go among the favorites becomes a tile, and a favorite in the list a row: they grow, the row less.
    @Test func whatChangesShapeGrows() {
        guard case .grow(let asTile)? = SidebarDropLanding.of(picture: row, place: tile, reduceMotion: false),
              case .grow(let asRow)? = SidebarDropLanding.of(picture: tile, place: row, reduceMotion: false) else {
            Issue.record("neither grows")
            return
        }
        #expect(asTile >= 0.85 && asTile < 0.9)
        #expect(asRow > 0.95 && asRow < 1)
    }
}
