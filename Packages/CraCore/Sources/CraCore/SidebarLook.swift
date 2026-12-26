import CoreGraphics
import Foundation

/// The spacing of the sidebar, the page card and the bar over a page. Cram wears Dia's, measured on Elena's screenshots of
/// Dia at 2x (25 Dec 2026: "take ... everything about tabs and sidebar ... from Dia"); Arc's stays for the scenarios written
/// with it (`CRA_TEST_KEEP_LINE`, scripts/scenario.sh) and as the values the settings' own tests are written in.
public struct SidebarLook: Equatable, Sendable {
    /// How far the rows', tiles' and header's fills stay in from the sidebar's edges.
    public let rowInset: CGFloat
    /// From a row's fill to its icon, and from the icon to the title.
    public let rowLeading: CGFloat
    public let titleGap: CGFloat
    /// The same from New Tab's plus.
    public let newTabTitleGap: CGFloat
    /// A favorite tile at the default tab height, and the gap between two.
    public let tileHeight: CGFloat
    public let tileGap: CGFloat
    public let tileCorner: CGFloat
    /// The page card's corner, and the room round it that the Margin setting starts on.
    public let cardCorner: CGFloat
    public let pageMargin: Double
    /// The bar over a page: as tall as puts its buttons on the traffic lights' line at `pageMargin`.
    public let barHeight: Double

    public static let arc = SidebarLook(rowInset: 8, rowLeading: 10, titleGap: 11,
                                        newTabTitleGap: CGFloat(SidebarRowLook.newTabTitleGap), tileHeight: 47, tileGap: 8,
                                        tileCorner: TabSize.arcTileCorner, cardCorner: 6, pageMargin: PageMargin.arc, barHeight: PaneBar.height)

    /// Dia: fills from 6 to 184 pt in a 190 pt sidebar; icons centred 17 pt into the fill, titles 33 pt in; tiles 41 pt
    /// tall and 7 pt apart, with 10 pt corners; the page card 5 pt in with a 13 pt corner in the window's 16.
    public static let dia = SidebarLook(rowInset: 6, rowLeading: 9, titleGap: 8, newTabTitleGap: 8,
                                        tileHeight: 41, tileGap: 7, tileCorner: Design.Radius.tile, cardCorner: Design.Radius.pageCard, pageMargin: 5, barHeight: 38)
}
