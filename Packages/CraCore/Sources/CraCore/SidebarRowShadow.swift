import Foundation

/// The shadow under the open tab's row in the sidebar on a light theme: the open favorite's (FavoriteTileShadow, Arc's,
/// GitHub #1237), so whatever is open sits at one height. Elena, 25 Dec 2026: the tabs "have too much shadow". Until then
/// it was Arc's row shadow of #831, black at 16 %, σ 0.8 pt: 13 % darker right under the row and gone 2 pt on, which drew
/// as a dark line. This one is 6 % there and fades over 5 pt, the shape of Dia's (TabLook). Still what #831 asked for: it
/// lies below the row, so the row reads as lifted.
public enum SidebarRowShadow {
    /// Of black, under the middle of a large shape.
    public static let opacity = 0.085
    /// The Gaussian's standard deviation, in points.
    public static let sigma = 2.0
    /// How far below the row the shadow sits, in points.
    public static let drop = 1.0

    /// What Core Animation needs to draw it: the open favorite's own values.
    public static let layerOpacity = 0.1
    public static let layerRadius = sigma
    public static let layerDrop = drop

    /// The layer's shadowOffset height that puts the shadow below the row: Core Animation's y runs up, except in a
    /// layer whose contents are flipped (a flipped view's).
    public static func layerOffsetHeight(contentsFlipped: Bool) -> Double {
        contentsFlipped ? layerDrop : -layerDrop
    }

    /// How far outside the row the shadow still shows, in points: past it, it darkens by less than half a level of 255. The
    /// layer that casts it is masked to everything outside the row out to here, so none of it falls inside the row, under
    /// its translucent white fill. Unmasked, Core Animation cast it from the row's whole shape and it showed through the
    /// fill: the open row came out a flat grey, 236 on a 245 sidebar instead of about 252 (joodaloop on #831, 6 Dec 2026).
    public static let reach = drop + 2.25 * sigma

    /// How much the shadow darkens what lies `d` points outside a straight edge of the row, far from its corners.
    public static func darkness(outside d: Double, edge: TabLook.Shadow.Edge) -> Double {
        TabLook.Shadow(opacity: opacity, sigma: sigma, drop: drop).darkness(outside: d, edge: edge)
    }
}
