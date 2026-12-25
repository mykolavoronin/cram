import CoreGraphics
import CraCore
import Testing

/// The sidebar's and the page card's spacing, Dia's as read off Elena's screenshots at 2x (25 Dec 2026).
struct SidebarLookTests {
    private let dia = SidebarLook.dia

    @Test func rowsSitWhereDiasDo() {
        // In points from the window's edge: the open row's fill starts at 6, its icon's middle is at 23, its title at 39.
        #expect(dia.rowInset == 6)
        #expect(dia.rowInset + dia.rowLeading + 8 == 23)
        #expect(dia.rowInset + dia.rowLeading + 16 + dia.titleGap == 39)
        #expect(dia.newTabTitleGap == dia.titleGap, "New lines up with the tabs over it")
    }

    @Test func threeFavoritesFillARowAsInDia() {
        // Dia's 190 pt sidebar: tiles at 6, 68 and 129, 54.5 wide and 41 tall.
        let grid = FavoritesLayout(count: 3, width: 190 - 2 * dia.rowInset, size: TabSize.arc.wearing(dia))
        #expect(grid.columns == 3 && grid.rowHeight == 41)
        for (i, x) in [6.5, 68, 129].enumerated() {
            #expect(abs(grid.frame(at: i).minX + dia.rowInset - x) <= 0.5)
            #expect(abs(grid.frame(at: i).width - 54.5) <= 0.5)
        }
        #expect(TabSize.arc.wearing(dia).tileCorner == TabSize.arc.rowCorner, "a tile is as round as a row")
    }

    /// Every tab height still leaves a tile taller than its icon.
    @Test func lowRowsKeepTheirTiles() {
        for height in 28...44 { #expect(TabSize(height: Double(height)).wearing(dia).tileHeight >= 16 + 2 * 4) }
    }

    /// The page card's corner stays inside the window's, and the bar's buttons stand on the traffic lights' line (24 pt down).
    @Test func thePageCardFitsTheWindowsCorner() {
        let window = Double(Design.Radius.window)
        #expect(PageMargin.cardRadius(margin: dia.pageMargin, windowRadius: window, base: Double(dia.cardCorner)) == 13)
        #expect(Double(dia.cardCorner) >= PageMargin.insideWindow(margin: dia.pageMargin, windowRadius: window))
        #expect(dia.pageMargin + dia.barHeight / 2 == 24)
    }

    /// Scenarios written with Arc's sidebar read Arc's numbers.
    @Test func arcsStaysAsItWas() {
        #expect(SidebarLook.arc.tileHeight == FavoritesLayout.tileHeight && SidebarLook.arc.tileGap == FavoritesLayout.gap)
        #expect(SidebarLook.arc.pageMargin == PageMargin.arc && SidebarLook.arc.barHeight == PaneBar.height)
        #expect(TabSize.arc.look == .arc)
    }
}
