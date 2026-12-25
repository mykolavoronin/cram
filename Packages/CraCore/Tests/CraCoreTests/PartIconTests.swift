import CoreGraphics
import CraCore
import Testing

/// The drawn icons of the bar's and Add's tiles.
struct PartIconTests {
    @Test(arguments: PartIcon.allCases)
    func everyLayerDrawsInsideItsGrid(icon: PartIcon) throws {
        #expect(!icon.parts.isEmpty)
        let grid = CGRect(x: 0, y: 0, width: PartIcon.grid, height: PartIcon.grid)
        for layer in icon.parts.flatMap(\.layers) {
            let path = try #require(PartIcon.cgPath(layer.path))
            #expect(grid.contains(path.boundingBoxOfPath))
        }
        let glyph = try #require(PartIcon.cgPath(icon.glyph))
        let half = PartIcon.glyphStroke / 2
        let drawn = glyph.boundingBoxOfPath.insetBy(dx: -half, dy: -half)
        #expect(CGRect(x: 0, y: 0, width: PartIcon.glyphGrid, height: PartIcon.glyphGrid).contains(drawn))
    }

    @Test(arguments: PartIcon.allCases)
    func everyIconTakesTheSpacesColour(icon: PartIcon) {
        #expect(icon.parts.flatMap(\.layers).contains { $0.role == .main })
    }

    @Test func theSecondColourNeverSinksIntoTheFirst() {
        let amber = PartIcon.colour(.pop, accent: RGB(0.42, 0.73, 0.85), dark: false)
        let teal = PartIcon.colour(.pop, accent: RGB(0.97, 0.84, 0.35), dark: false)
        #expect(amber.r > amber.b)
        #expect(teal.b > teal.r)
        // A grey has no hue to clash with.
        #expect(PartIcon.colour(.pop, accent: RGB(0.5, 0.5, 0.5), dark: false) == amber)
    }

    @Test func aPaleSpaceWritesInInk() {
        #expect(PartIcon.colour(.onmain, accent: RGB(0.97, 0.84, 0.35), dark: false) == PartIcon.colour(.ink, accent: .white, dark: false))
        #expect(PartIcon.colour(.onmain, accent: RGB(0.4, 0.4, 0.54), dark: false) != PartIcon.colour(.ink, accent: .white, dark: false))
    }

    @Test(arguments: ["", "10 10", "L4 4", "M1", "M1 1A2 2 0 0 1 3 3", "M1 1C2 2"])
    func aBrokenPathIsNil(d: String) { #expect(PartIcon.cgPath(d) == nil) }

    @Test(arguments: PartIcon.allCases)
    func everyIconMovesPartsItHas(icon: PartIcon) {
        #expect(!icon.moves.isEmpty)
        let names = Set(icon.parts.map(\.name))
        for move in icon.moves { #expect(names.contains(move.part)) }
        // Two moves of one part would fight over it.
        #expect(Set(icon.moves.map(\.part)).count == icon.moves.count)
    }
}
