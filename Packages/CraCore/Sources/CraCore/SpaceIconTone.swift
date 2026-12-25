import Foundation

/// The colour a space's icon is drawn in: its own theme's, so the icon, the sidebar and the rest of the window's chrome say
/// which space it is together, and a row of spaces isn't a row of the same ink. Cra's own: Arc draws every symbol in the
/// open space's ink. There is nothing to pick apart from the theme.
public enum SpaceIconTone {
    /// What an icon keeps against the sidebar behind it, WCAG's floor for a glyph.
    public static let minimumContrast = 3.0
    /// A theme with less colour than this (a grey, Arc's off-white swatch) has none to give: its icon keeps the ink.
    static let minimumChroma = 0.06

    /// `theme`'s colour for its space's icon over the sidebar of `ground`, the open space's theme. `lightInk`: that sidebar
    /// has white text, so the icon is a light tone of the colour, else a deep one. nil for a theme without a colour.
    public static func tone(of theme: SpaceTheme, over ground: SpaceTheme, systemDark: Bool, lightInk: Bool) -> RGB? {
        guard let source = source(of: theme) else { return nil }
        let shown = ground.resolved(systemDark: systemDark)
        let grounds: [RGB]
        if systemDark {
            let (top, bottom) = shown.sidebarOnDark
            grounds = [top, bottom]
        } else {
            grounds = [shown.sidebarTopOnLight]
        }
        let (h, s, _) = SpaceTheme.hsl(source)
        // A muted theme's icon is a little clearer than its sidebar, as it has far less room to show the colour in.
        let saturation = max(s, 0.5)
        func at(_ l: Double) -> RGB {
            let c = AskOnPageTone.at(h, saturation, l)
            return RGB(c.r, c.g, c.b)
        }
        func reads(_ c: RGB) -> Bool { grounds.allSatisfy { MobileSpaces.contrast(c, $0) >= minimumContrast } }
        var l = lightInk ? 0.7 : 0.45
        while !reads(at(l)) {
            l += lightInk ? 0.01 : -0.01
            guard (0.0...1.0).contains(l) else { return nil }
        }
        return at(l)
    }

    /// The colour the theme is known by: the first one on the editor's pad, else the most colourful of either half, so an
    /// Auto space's icon keeps its hue when macOS turns dark.
    static func source(of theme: SpaceTheme) -> RGB? {
        func colour(_ hex: String) -> RGB? { HexColor.components(hex).map { RGB($0.r, $0.g, $0.b) } }
        func chroma(_ c: RGB) -> Double { max(c.r, c.g, c.b) - min(c.r, c.g, c.b) }
        let pad = theme.key?.first.flatMap(colour)
        let found = pad ?? (theme.colors + (theme.dark?.colors ?? [])).compactMap(colour).max { chroma($0) < chroma($1) }
        return found.flatMap { chroma($0) >= minimumChroma ? $0 : nil }
    }
}
