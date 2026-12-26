import CoreGraphics
import CraCore
import Testing

/// The tiles at the foot of ⌘T's bar (after Dia's new tab; not in Arc).
struct NewTabTilesTests {
    @Test func addsTilesWithoutThePage() {
        #expect(NewTabTiles.tiles(hidden: ["easel"], incognito: false, hasAction: { _ in true }).map(\.item)
                == [.chat, .newNote, .schedule, .autopilot])
        #expect(NewTabTiles.tiles(hidden: ["easel", "note"], incognito: false, hasAction: { _ in true }).map(\.item)
                == [.chat, .schedule, .autopilot])
    }

    @Test func neverOneAlone() {
        #expect(NewTabTiles.tiles(hidden: ["easel"], incognito: false).isEmpty)
        #expect(NewTabTiles.tiles(hidden: [], incognito: true, hasAction: { _ in true }).isEmpty)
    }

    @Test func onlyInTheNewTabBarWithRoomForThem() {
        func fits(add: Bool = true, newTab: Bool = true, centred: Bool = true, width: Double = 766, room: Double = 520) -> Bool {
            NewTabTiles.fits(count: 4, addButton: add, newTab: newTab, centred: centred, width: width, room: room, bar: 328)
        }
        #expect(fits())
        #expect(!fits(add: false))
        #expect(!fits(newTab: false))
        #expect(!fits(centred: false))
        #expect(!fits(room: 400))
        #expect(!fits(width: 380))
    }

    @Test func theyGoAsSoonAsSomethingIsTyped() {
        #expect(NewTabTiles.shows(typed: "", scoped: false, notice: false))
        #expect(!NewTabTiles.shows(typed: "a", scoped: false, notice: false))
        #expect(!NewTabTiles.shows(typed: "", scoped: true, notice: false))
        #expect(!NewTabTiles.shows(typed: "", scoped: false, notice: true))
    }

    @Test func inTheMiddleAsFarApartAsDias() throws {
        let frames = NewTabTiles.frames(count: 4, width: 766, top: NewTabTiles.inset)
        let first = try #require(frames.first), last = try #require(frames.last)
        #expect(abs(first.minX - (766 - last.maxX)) <= 1)
        #expect(first.minY == NewTabTiles.height - last.maxY)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $1.midX - $0.midX == NewTabTiles.pitch })
        // Closer in a narrower bar, never over one another.
        let close = NewTabTiles.frames(count: 4, width: 440)
        #expect(close.count == 4)
        #expect(zip(close, close.dropFirst()).allSatisfy { $0.maxX <= $1.minX })
        #expect(NewTabTiles.frames(count: 4, width: 400).isEmpty)
    }

    /// Under the home page's box; the sites someone added stand under them, and stay when there is no room for both.
    @Test func onTheHomePage() throws {
        let box = RiseLayout.barFrame(cardWidth: 1000, cardHeight: 800)
        let tiles = NewTabTiles.pageFrames(count: 4, box: box, width: 1000, height: 800, sites: true)
        let sites = RiseLayout.siteFrames(cardWidth: 1000, cardHeight: 800, count: 3, drop: NewTabTiles.sitesDrop)
        let tile = try #require(tiles.first), site = try #require(sites.first)
        #expect(tile.minY == box.maxY + NewTabTiles.underBox)
        #expect(site.minY == tile.maxY + NewTabTiles.under)
        let low = RiseLayout.barFrame(cardWidth: 1000, cardHeight: 480)
        #expect(NewTabTiles.pageFrames(count: 4, box: low, width: 1000, height: 480, sites: true).isEmpty)
        #expect(!RiseLayout.siteFrames(cardWidth: 1000, cardHeight: 480, count: 3).isEmpty)
    }
}
