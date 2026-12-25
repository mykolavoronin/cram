import Foundation
import Testing
@testable import CraCore

/// Tabs drawn lighter, as in Dia and Arc (Elena, 25 Dec 2026), read from Elena's Dia screenshots at 2x in a light space.
struct TabLookTests {
    /// How much darker the sidebar is, by points outside an edge: under the open row and the open favorite, beside the page
    /// card, and above the card and the row. One shadow fits them all.
    static let below: [(Double, Double)] = [(0.25, 0.085), (0.75, 0.081), (1.25, 0.061), (1.75, 0.049), (2.25, 0.041),
                                            (2.75, 0.028), (3.25, 0.020), (4.25, 0.008)]
    static let beside: [(Double, Double)] = [(0.25, 0.066), (0.75, 0.049), (1.25, 0.041), (1.75, 0.029), (2.25, 0.016), (3.25, 0.008)]
    static let above: [(Double, Double)] = [(0.25, 0.033), (0.75, 0.029), (1.25, 0.017), (1.75, 0.012), (2.25, 0.004)]

    @Test func thePageCardCastsDiasShadow() {
        for (edge, points) in [(TabLook.Shadow.Edge.below, Self.below), (.beside, Self.beside), (.above, Self.above)] {
            for (d, dia) in points {
                let cram = TabLook.card.darkness(outside: d, edge: edge)
                #expect(abs(cram - dia) < 0.01, "\(edge) \(d) pt: Cram \(cram), Dia \(dia)")
            }
        }
    }

    /// The row and the favorite sit lower than the page: the same shape, lighter.
    @Test func theOpenRowIsSofterThanThePage() {
        #expect(SidebarRowShadow.sigma == TabLook.card.sigma && SidebarRowShadow.drop == TabLook.card.drop)
        #expect(SidebarRowShadow.opacity < TabLook.card.opacity)
    }

    /// Dia's hovered row over its sand-coloured sidebar (244, 227, 200): (249, 243, 231) in the recording.
    @Test func aHoveredRowLightensOverAColour() {
        let tone = TabLook.rowHover(dark: false, ground: 0.89)
        #expect(tone.white)
        for (ground, dia) in [(244.0, 249.0), (227, 243), (200, 231)] {
            #expect(abs(ground + (255 - ground) * tone.alpha - dia) < 2)
        }
        #expect(TabLook.tileHover(dark: false, ground: 0.89) == tone, "a favorite lights up the same")
        #expect(tone.alpha < TabLook.openWhite, "and less than the open one")
    }

    /// Over a nearly white space white wouldn't show: Arc's darkening stays. Elsewhere a hover always shows, and never
    /// looks like the open tab (over a blue space the first version did: 222 beside the open tab's 236).
    @Test func aHoverShowsAndIsNeverTakenForTheOpenTab() {
        #expect(!TabLook.rowHover(dark: false, ground: 1).white)
        #expect(TabLook.tileHover(dark: false, ground: 1) == SidebarTones.pillHover(dark: false))
        for g in stride(from: 0.4, through: 1, by: 0.01) {
            let t = TabLook.rowHover(dark: false, ground: g)
            let lift = t.white ? t.alpha * (1 - g) : t.alpha * g
            #expect(lift > 0.035, "at \(g)")
            if g < 0.75 { #expect(lift < 0.4 * TabLook.openWhite * (1 - g), "at \(g)") }
        }
        #expect(TabLook.openWhiteDark > 2 * TabLook.rowHover(dark: true, ground: 0.2).alpha)
    }

    @Test func aDarkSpaceKeepsArcsHover() {
        #expect(TabLook.rowHover(dark: true, ground: 0.2) == .init(white: true, alpha: 0.07))
        #expect(TabLook.tileHover(dark: true, ground: 0.2) == SidebarTones.pillHover(dark: true))
    }

    /// 38 pt fills 3 pt apart, corners of 10, as in Dia.
    @Test func aRowsShape() {
        let size = TabSize.arc
        #expect(size.rowHeight - 2 * TabSize.fillInset == 38)
        #expect(size.rowSpacing + 2 * TabSize.fillInset == 3)
        #expect(size.tabFillCorner == 10)
    }
}
