import Foundation
import Testing
@testable import CraCore

/// The shadow under the open tab's row (GitHub #831): the open favorite's, so whatever is open sits at one height. Elena
/// asked for less shadow on 25 Dec 2026; Arc's own row shadow, 13 % right under the row, drew as a dark line.
struct SidebarRowShadowTests {
    @Test(.bug("https://github.com/crabrowser/cra/issues/831"))
    func isTheOpenFavoritesSoftShadow() throws {
        // What Arc's capture shows round the open favorite at 2x, of 255 on white: 13 below, 9 beside, 5 above (#1237).
        for (edge, levels) in [(TabLook.Shadow.Edge.below, 13.0), (.beside, 9.0), (.above, 5.0)] {
            let drawn = SidebarRowShadow.darkness(outside: 0.25, edge: edge) * 255
            #expect(abs(drawn - levels) < 1.5, "\(edge): \(drawn), Arc \(levels)")
        }
        let tile = try #require(FavoriteTileShadow.arc(selected: true))
        #expect(SidebarRowShadow.layerOpacity == tile.opacity)
        #expect(SidebarRowShadow.layerRadius == tile.radius)
        #expect(SidebarRowShadow.layerDrop == tile.offsetDown)
    }

    /// The row reads as lifted, not inset: the shadow is darker under it than over it, and never a dark line.
    @Test(.bug("https://github.com/crabrowser/cra/issues/831"))
    func liesBelowTheRowNotAbove() {
        let under = SidebarRowShadow.darkness(outside: 0.25, edge: .below)
        let over = SidebarRowShadow.darkness(outside: 0.25, edge: .above)
        #expect(under > 2 * over)
        #expect(under < 0.07)
    }

    /// The sidebar's rows are flipped views: there Core Animation's offset has to be positive to go down.
    @Test(.bug("https://github.com/crabrowser/cra/issues/831"))
    func theLayerOffsetPointsDownInFlippedAndUnflippedLayers() {
        #expect(SidebarRowShadow.layerOffsetHeight(contentsFlipped: true) == SidebarRowShadow.layerDrop)
        #expect(SidebarRowShadow.layerOffsetHeight(contentsFlipped: false) == -SidebarRowShadow.layerDrop)
        #expect(SidebarRowShadow.layerDrop > 0)
    }

    /// The mask that keeps the shadow off the row reaches as far as the shadow shows: past it, nothing a screen can draw
    /// is cut off (under half a level of 255 below the row, the darkest side).
    @Test(.bug("https://github.com/crabrowser/cra/issues/831"))
    func theMaskReachesAsFarAsTheShadowShows() {
        #expect(SidebarRowShadow.darkness(outside: SidebarRowShadow.reach, edge: .below) < 0.5 / 255)
        #expect(SidebarRowShadow.darkness(outside: SidebarRowShadow.reach - 1.5, edge: .below) > 0.5 / 255)
    }
}
