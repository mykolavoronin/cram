import CoreGraphics
import Foundation

/// How a tab looks in the sidebar, and the page it opens beside it: one soft shadow for whatever is in front, white under
/// the pointer, a thin light edge on the open one. Elena's choice for Cram (25 Dec 2026: "too much shadow", "more like
/// Dia and Arc"), measured on Elena's Dia screenshots at 2x, light space. In Dia the open row, the open favorite and the
/// page card cast the same shadow: a Gaussian of about 2 pt, 1 pt down. Cra's open row had Arc's older, harder one: 13 %
/// darker right under the row and gone within 2 pt, which drew as a dark line.
public enum TabLook {
    /// A black shadow as a Gaussian: how dark it would be under the middle of a large shape, its σ and how far down.
    public struct Shadow: Equatable, Sendable {
        public let opacity: Double, sigma: Double, drop: Double

        public enum Edge: Sendable { case above, beside, below }

        /// How much it darkens what lies `d` points outside a straight edge, far from the corners.
        public func darkness(outside d: Double, edge: Edge) -> Double {
            let shift: Double = switch edge { case .above: drop; case .beside: 0; case .below: -drop }
            return opacity * 0.5 * erfc((d + shift) / (sigma * 2.0.squareRoot()))
        }
    }

    /// The page card and split panes: Dia's, about 9 % darker right under the card, 6 % beside it, gone within 5 pt. Cra's
    /// spread nearly twice as far and was about twice as dark.
    public static let card = Shadow(opacity: 0.135, sigma: 2, drop: 1)

    /// Under the pointer over a dark space, a row lightens as in Arc. Over a light one it lightens too, as in Dia, unless the
    /// space is so light that nobody would see it: there it darkens, as Arc's. `ground` is the space's brightness, 0 to 1.
    public static func rowHover(dark: Bool, ground: Double) -> SidebarTones.Tone {
        if dark { return .init(white: true, alpha: 0.07) }
        return hoverWhite(ground: ground).map { .init(white: true, alpha: $0) } ?? .init(white: false, alpha: 0.045)
    }

    /// The same for a favorite and the address pill, which have a fill at rest.
    public static func tileHover(dark: Bool, ground: Double) -> SidebarTones.Tone {
        (dark ? nil : hoverWhite(ground: ground)).map { .init(white: true, alpha: $0) } ?? SidebarTones.pillHover(dark: dark)
    }

    /// How much lighter a hovered row gets, whatever the space's colour: what Dia's white at 55 % gives on Elena's sand.
    /// The same 55 % over a stronger colour came out nearly as white as the open tab beside it.
    static let hoverLift = 0.06

    /// The white that lifts `ground` that much; nil where it would take more than Dia's.
    static func hoverWhite(ground: Double) -> Double? {
        let alpha = hoverLift / max(0.001, 1 - ground)
        return alpha <= 0.6 ? alpha : nil
    }

    /// The open row's and the open favorite's fill on a light space: white, as Arc's and Dia's rows. Arc's open favorite had
    /// white at 38 %, close to the tiles beside it.
    public static let openWhite = 0.74
    /// The open row on a dark space, well above a hovered one's 7 %. It was 13 %, and 17 % was still hard to tell apart (seen
    /// running, 25 Dec 2026).
    public static let openWhiteDark = 0.22

    /// The light edge round the open row on a light space, over its white.
    public static let edgeWhite = 0.9
    public static let edgeWidth = 0.5

    /// The outline round the focused pane of a split, in the space's colour: Arc's at half strength. Dia draws none.
    public static let paneRing = 0.5

    /// Each pane's pill in an open split's row, over the row's white: Arc's was 7 %, two grey boxes in a white one.
    public static func splitPill(dark: Bool) -> Double { dark ? 0.07 : 0.04 }

    /// How strongly the icon's own colours, blurred, show in the open favorite's rim over Arc's rim in its main colour.
    public static let ringOpacity = 0.35
}
