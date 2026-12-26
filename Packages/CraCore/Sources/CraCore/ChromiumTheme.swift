import Foundation

/// The colour Chromium's own dialogs and lists take (the HTTP sign-in, saved addresses and passwords under a field, device
/// and Cast choosers, passkeys, "Page Unresponsive"): the space's, set through the preference behind Chromium's own
/// Appearance ▸ Colors, so nothing in Chromium is changed for it (Elena, 25 Dec 2026). Chromium derives paper, buttons and
/// text from it and keeps them readable. Their shape, and web pages' own form controls, stay as they are.
public enum ChromiumTheme {
    public static let colorPref = "browser.theme.user_color2"
    public static let variantPref = "browser.theme.color_variant2"

    /// The preferences for a space's colour, as JSON: Chromium's calm variant ("tonal spot"), then the colour, an opaque
    /// ARGB in a signed 32-bit number, which Chromium repaints at. nil for text that is no colour.
    public static func preferences(accent hex: String) -> [(pref: String, json: String)]? {
        guard let c = HexColor.components(hex) else { return nil }
        let part = { (v: Double) in UInt32((v * 255).rounded()) }
        let argb = 0xFF00_0000 | part(c.r) << 16 | part(c.g) << 8 | part(c.b)
        return [(variantPref, "1"), (colorPref, String(Int32(bitPattern: argb)))]
    }

    /// Each profile's space: the one its first window shows, or else the first space on it. A profile is nil for Default.
    public static func spaces<Space: Hashable>(shown: [Space], all: [Space], profile: (Space) -> UUID?) -> [UUID?: Space] {
        (shown + all).reduce(into: [:]) { spaces, space in
            let id = profile(space)
            if spaces.index(forKey: id) == nil { spaces[id] = .some(space) }
        }
    }
}
