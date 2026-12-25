import CoreGraphics
@testable import CraCore
import Foundation
import Testing

/// The drawn icons of the bar's and Add's tiles.
struct PartIconTests {
    @Test(arguments: PartIcon.allCases)
    func everyPartIsAWholeDrawing(icon: PartIcon) throws {
        #expect(!icon.parts.isEmpty)
        #expect(icon.parts.contains(where: \.casts))
        #expect(Set(icon.parts.map(\.name)).count == icon.parts.count)
        for part in icon.parts {
            let svg = icon.svg(part, accent: RGB(0.42, 0.73, 0.85))
            // No colour is left open, and it parses.
            #expect(!svg.contains("{"))
            #expect(XMLParser(data: Data(svg.utf8)).parse())
            for use in svg.matches(of: #/url\(\#(\w+)\)/#) { #expect(svg.contains("id=\"\(use.1)\""), "\(part.name) \(use.1)") }
        }
        #expect(XMLParser(data: Data(icon.glyphSVG.utf8)).parse())
        #expect(icon.glyphSVG.contains(" d=\"M"))
    }

    @Test(arguments: PartIcon.allCases)
    func everyIconTakesTheSpacesColour(icon: PartIcon) {
        let red = icon.parts.map { icon.svg($0, accent: RGB(0.95, 0.37, 0.42)) }
        #expect(red != icon.parts.map { icon.svg($0, accent: RGB(0.42, 0.73, 0.85)) })
    }

    @Test(arguments: PartIcon.allCases)
    func everyMoveHasItsPart(icon: PartIcon) {
        #expect(!icon.moves.isEmpty)
        for move in icon.moves { #expect(icon.parts.contains { $0.name == move.part }, "\(move.part)") }
    }

    /// What moves as one turns about one point.
    @Test func whatLiesOnAMovingPartKeepsItsPivot() {
        func pivot(_ icon: PartIcon, _ part: String) -> CGPoint? { icon.parts.first { $0.name == part }?.pivot }
        #expect(pivot(.add, "plus") == pivot(.add, "sheet"))
        #expect(pivot(.task, "eyes") == pivot(.task, "head"))
    }

    /// As Chromium mixes them (color-mix in oklab), which is how the pictures were drawn.
    @Test func tonesMixAsTheDrawingDid() {
        let accent = RGB(0xED / 255.0, 0xB0 / 255.0, 0x2B / 255.0)
        #expect(PartIcon.hex(PartIcon.colour(.main, accent: accent)) == "#edb02b")
        #expect(PartIcon.hex(PartIcon.colour(.hi, accent: accent)) == "#efb84a")
        #expect(PartIcon.hex(PartIcon.colour(.lo, accent: accent)) == "#e3a828")
        #expect(PartIcon.hex(PartIcon.colour(.pale, accent: accent)) == "#fae7c4")
        #expect(PartIcon.hex(PartIcon.colour(.deep, accent: accent)) == "#806023")
    }

    /// Sand, white and the like would vanish into the white edge.
    @Test(arguments: SpaceColorPresets.brand + SpaceColorPresets.pastel + SpaceColorPresets.greyscale)
    func aPaleSpaceStillShows(hex: String) throws {
        let c = try #require(HexColor.components(hex))
        let main = PartIcon.colour(.main, accent: RGB(c.r, c.g, c.b))
        #expect(MobileSpaces.contrast(main, .white) >= 1.38)
        #expect(MobileSpaces.contrast(PartIcon.colour(.onmain, accent: RGB(c.r, c.g, c.b)), main) >= 1.6)
    }
}
