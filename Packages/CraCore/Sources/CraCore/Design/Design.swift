import CoreGraphics
import Foundation

/// Cra's design vocabulary: the corner, ink, motion, shadow and type values a view takes by the role of what it draws,
/// so the same role looks and moves the same on every screen (docs/design-system.md).
///
/// It isn't a scale Cra picked. The corners and shadows are Dia's (Cram, 25 Dec 2026), the inks and timings Arc's, so each token is one role's value. Where no measurement is recorded the comment says so, and so does
/// the gallery (DesignGallery): measure Arc before moving other views onto such a token. Where a surface's measured enum already holds
/// it (SidebarHoverTiming, ToolbarColor, LinkSummaryCard…) the token reads it from there: one number, written down
/// once with its measurement. A surface Arc draws differently keeps its own enum, with the measurement beside it.
///
/// scripts/lint.py's design rules fail a view that writes a radius, duration, font size or ink alpha as a number, or
/// draws a circular corner, beyond what Tests/lint-baseline.txt grandfathers.
public enum Design {
    /// Corner radii by role, drawn continuous (Arc's and macOS' shape; SwiftUI's RoundedRectangle is continuous by
    /// default, a CALayer needs `cornerCurve = .continuous`). A shape inside another takes `concentric`.
    public enum Radius {
        // Cram's one family (Elena, 25 Dec 2026: "consistent and really polished", "Dia and Arc both"), measured on Elena's
        // screenshots of Dia at 2x: 16 the window, 14 what floats over it, 13 the page card in it, 10 a row, a tile or a
        // button, 8 a button in a dialog. A card that hangs from a button with a tail is 18, a
        // box to type into 20.
        /// The browser window, macOS' own (`DrawnWindowShadow.cornerRadius` reads it); Dia's is the same.
        public static let window: CGFloat = 16
        /// The page card and the panes of a split, 5 pt in from the window's edge (Arc 1.170's was 6 at 10 pt).
        public static let pageCard: CGFloat = 13
        /// A menu: back/forward, the sidebar's search, + and … menus (Arc 1.172's was 12).
        public static let menu: CGFloat = 14
        /// A highlighted row in one of those menus (Arc 1.172's was 7).
        public static let menuRow: CGFloat = 10
        /// A small popover anchored to a button: the permission prompt (Arc 1.172.2's was 10), the capture menu.
        public static let popover: CGFloat = 14
        /// A dialog over the window (Dia's "Connect Google Calendar").
        public static let dialog: CGFloat = 14
        /// A large card with a tail under the button it belongs to (Dia's tab card).
        public static let tailCard: CGFloat = 18
        /// A box to type into that stands by itself: the ⌘T bar, the chat's field, the home page's box. Dia's two, fitted on
        /// Elena's screenshots at 2x, are 19 to 20 (Arc 1.175's bar was 12).
        public static let field: CGFloat = 20
        /// A card that opens over a link or a tab under the pointer (LinkSummaryCardLayout, TabHoverCardMetrics).
        public static let hoverCard: CGFloat = LinkSummaryCardLayout.cornerRadius
        /// A toast at the bottom of the window (ShinyToast, Arc 1.177).
        public static let toast: CGFloat = 12
        /// A favorite tile, as the rows under it (Arc 1.177's was 12), and a tile in a card.
        public static let tile: CGFloat = 10
        /// The fill under a glyph button the pointer is over: the toolbar's and a sidebar row's. Not
        /// measured. The sidebar's header, Library, Space icons and + are 6 (Arc 1.177), their own role.
        public static let glyphButton: CGFloat = 7
        /// A push button in a dialog (DialogButton). Not measured.
        public static let dialogButton: CGFloat = 8
        /// A text field in a dialog (Arc 1.171's Edit Pinned URL, 37 pt tall).
        public static let dialogField: CGFloat = 5.5
        /// A grouped card in Settings (Arc 1.172.2; SettingsMetrics.cardCorner).
        public static let settingsCard: CGFloat = 5.5
        /// A state badge (the permission prompt's, Arc 1.172.2).
        public static let badge: CGFloat = 4

        /// The corner of a shape `inset` points inside one whose corner is `outer`, so the two curves stay parallel.
        public static func concentric(outer: CGFloat, inset: CGFloat) -> CGFloat {
            CornerRoundness.concentric(outer: outer, inset: inset)
        }
    }

    /// Grey fills and inks by role, as white (1) or black (0) at an opacity, for a dark or a light ground.
    public enum Ink {
        public typealias Fill = ToolbarColor.Fill

        /// Under a glyph button the pointer is over, on a bar or a panel (GitHub #694; Arc 1.174 measured on a white bar).
        public static func glyphHover(light: Bool) -> Fill { ToolbarColor.hover(light: light) }
        /// Under a list row the pointer is over (Arc 1.170 live: a hovered row darkens 4.5 %; SpacePalette.hoverFill).
        /// The dark ground's 7 % isn't measured.
        public static func rowHover(light: Bool) -> Fill { light ? Fill(white: 0, alpha: 0.045) : Fill(white: 1, alpha: 0.07) }
        /// Text on a neutral ground: primary, secondary and tertiary (SpacePalette's inks, not measured; on a light ground primary
        /// is the favorite card's 85 %, where a sidebar theme takes its own ink instead).
        public static func text(_ level: TextLevel, light: Bool) -> Fill {
            switch (level, light) {
            case (.primary, false): return Fill(white: 1, alpha: 0.92)
            case (.secondary, false): return Fill(white: 1, alpha: 0.6)
            case (.tertiary, _): return Fill(white: light ? 0 : 1, alpha: 0.38)
            case (.primary, true): return Fill(white: 0, alpha: 0.85)
            case (.secondary, true): return Fill(white: 0, alpha: 0.5)
            }
        }
        /// A hairline between sections (SpacePalette.separator). Not measured.
        public static func separator(light: Bool) -> Fill { light ? Fill(white: 0, alpha: 0.09) : Fill(white: 1, alpha: 0.12) }

        public enum TextLevel: CaseIterable, Sendable { case primary, secondary, tertiary }
    }

    /// Durations by role, in seconds, and what Reduce Motion leaves of them.
    public enum Motion {
        /// A hover fill fading in or out on a control (Arc 1.177 at 120 Hz, PR #1694).
        public static let hover: Double = SidebarHoverTiming.control
        /// A small button inside a row (a tab's ✕) fading in (Arc 1.177).
        public static let rowButtonHover: Double = SidebarHoverTiming.tabRowButton
        /// A button pressed down and let go (Arc 1.177; SidebarButtonPress).
        public static let press: Double = SidebarButtonPress.duration
        /// The sidebar sliding in or out (SidebarMotion).
        public static let sidebarSlide: Double = SidebarMotion.duration

        /// The fade that stands in with Reduce Motion on for something that otherwise grows, slides or springs in or out.
        /// Cra's own, not measured.
        public static let fade: Double = 0.15

        /// The three springs everything new moves on. Cram's own, picked with Elena on the mockup of 25 Dec 2026, not measured;
        /// a surface with a movement measured from Arc keeps Arc's.
        /// Hover, press, a row lighting up: no bounce.
        public static let quick = Spring(response: 0.22, damping: 1)
        /// Something taking its place: the bar becoming the chat, a pane, a pane shrinking to its picture.
        public static let settle = Spring(response: 0.42, damping: 0.86)
        /// Something appearing: a tile, a menu, a note landing. Goes past its place once, a little.
        public static let lively = Spring(response: 0.40, damping: 0.62)

        /// What a movement lasts with Reduce Motion on: nothing. A fade of colour or opacity alone may keep its
        /// duration; anything that moves, scales or springs takes this, and what would then just appear fades (`fade`).
        public static func moving(_ duration: Double, reduceMotion: Bool) -> Double { reduceMotion ? 0 : duration }
    }

    /// Shadows by elevation: opacity, blur radius and vertical offset (AppKit's flipped y: negative falls downwards).
    public struct Shadow: Equatable, Sendable {
        public let opacity: Double
        public let radius: CGFloat
        public let y: CGFloat

        /// A see-through card drawn in the window: the find bar, Ask on Page's card (CardShadow, #1927).
        public static let card = Shadow(opacity: Double(CardShadow.opacity), radius: CardShadow.radius, y: -CardShadow.drop)
        /// A popover or menu over the window: Dia's search menu, 9 % darker at its edge and gone within 14 pt. It stands on
        /// a hairline (`popoverLine`) rather than on a dark shadow. Cra's was 25 %.
        public static let popover = Shadow(opacity: 0.14, radius: 6, y: -2)
        /// A card that opens over a link or a tab under the pointer: the same, a little higher. Not measured; it was 35 %.
        public static let hoverCard = Shadow(opacity: 0.18, radius: 8, y: -3)
        /// The half-point line round a popover, menu or hover card on a light ground (Dia's search menu).
        public static let popoverLine = Ink.Fill(white: 0, alpha: 0.24)
    }

    /// Font sizes by role, in points (system font).
    public enum TypeSize {
        /// A sidebar row's title at the default density (Arc's 14; CraMetrics.titleSize).
        public static let rowTitle: CGFloat = 14
        /// Body text in Settings rows (Arc 1.172.2), popovers, menus and buttons.
        public static let body: CGFloat = 13
        /// A tooltip (ArcTooltip, Arc 1.171).
        public static let tooltip: CGFloat = 12
        /// A Settings row's description (Arc 1.172.2) and other secondary lines.
        public static let caption: CGFloat = 11
        /// A count badge. Not measured.
        public static let badge: CGFloat = 10
        /// A toast's message (ShinyToast).
        public static let toast: CGFloat = 14
        /// A dialog's title (AppDialog; Arc's New Profile dialog).
        public static let dialogTitle: CGFloat = 17.5
    }
}
