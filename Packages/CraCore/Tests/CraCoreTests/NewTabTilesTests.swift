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
        func fits(add: Bool = true, newTab: Bool = true, centred: Bool = true, room: Double = 520) -> Bool {
            NewTabTiles.fits(addButton: add, newTab: newTab, centred: centred, room: room, bar: 328)
        }
        #expect(fits())
        #expect(!fits(add: false))
        #expect(!fits(newTab: false))
        #expect(!fits(centred: false))
        #expect(!fits(room: 400))
    }

    @Test func theyGoAsSoonAsSomethingIsTyped() {
        #expect(NewTabTiles.shows(typed: "", scoped: false, notice: false))
        #expect(!NewTabTiles.shows(typed: "a", scoped: false, notice: false))
        #expect(!NewTabTiles.shows(typed: "", scoped: true, notice: false))
        #expect(!NewTabTiles.shows(typed: "", scoped: false, notice: true))
    }

    @Test func inTheMiddleOfTheirStrip() throws {
        let frames = NewTabTiles.frames(count: 4, width: 700)
        let first = try #require(frames.first), last = try #require(frames.last)
        #expect(first.minX == 700 - last.maxX)
        #expect(first.minY == NewTabTiles.height - last.maxY)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.maxX == $1.minX })
    }
}
