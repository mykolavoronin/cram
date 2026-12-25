import CoreGraphics
import Foundation

/// Space Color…: a space's color from eight swatches and how much of it, from a light wash at 0 up to 11 on a knob.
/// After the theme control on arc.net (25 Dec 2026). It sets the same theme the full editor (Edit Theme Color…) does:
/// the swatch is the pad's one color, the knob the intensity. Grain, texture and Auto, Light or Dark stay as they are.
public enum SpaceColorDial {
    public static let last = 11
    /// Where the knob stands for a space that had no color.
    public static let start = 6
    /// The knob turns from here to the same angle on the other side, 0° at twelve o'clock.
    public static let sweep = 135.0

    /// The swatches, the groups' eight colors (GroupColor), in their order.
    public static let colors = GroupColor.dias

    /// A swatch's color as a theme keeps it.
    public static func hex(_ color: GroupColor) -> String {
        switch color {
        case .neutral: "#8E8E93"
        case .green: "#3EB489"
        case .blue: "#3A88C4"
        case .purple: "#5F5B9E"
        case .amber: "#E3AC38"
        case .rose: "#D37B8B"
        case .red: "#C1575C"
        case .orange: "#D87249"
        case .custom: color.rawValue
        }
    }

    /// The swatch that is the theme's one color; nil for any other color, a gradient or none.
    public static func color(of theme: SpaceTheme) -> GroupColor? {
        guard let key = theme.key, key.count == 1 else { return nil }
        return colors.first { hex($0) == key[0].uppercased() }
    }

    /// Arc's colorless theme: its tint is fixed (SpaceThemeVariants.colourless), so there is nothing to turn up yet.
    static func isColorless(_ theme: SpaceTheme) -> Bool { theme.key?.isEmpty == true }

    public static func step(of theme: SpaceTheme) -> Int {
        isColorless(theme) ? 0 : Int((min(max(theme.intensity, 0), 1) * Double(last)).rounded())
    }

    static func intensity(_ step: Int) -> Double { Double(min(max(step, 0), last)) / Double(last) }

    /// The theme with the knob at `step`: its colors as they are, both halves of an Auto theme alike. A colorless one
    /// takes the neutral swatch, so the knob always does something.
    public static func turned(_ theme: SpaceTheme, to step: Int) -> SpaceTheme {
        guard step != Self.step(of: theme) else { return theme }
        if isColorless(theme) { return colored(theme, .neutral, step: step) }
        var out = theme
        out.intensity = intensity(step)
        out.dark?.intensity = intensity(step)
        return out
    }

    /// The theme in a swatch's color with the knob where it is; from none or 0, where nothing would show, at `start`.
    public static func picked(_ theme: SpaceTheme, _ color: GroupColor) -> SpaceTheme {
        let step = step(of: theme)
        return colored(theme, color, step: step == 0 ? start : step)
    }

    private static func colored(_ theme: SpaceTheme, _ color: GroupColor, step: Int) -> SpaceTheme {
        var out = SpaceThemeVariants.theme(key: [hex(color)], intensity: intensity(step), noise: theme.noise, appearance: theme.appearance)
        out.texture = theme.texture
        return out
    }

    /// The knob's angle in degrees clockwise from twelve o'clock.
    public static func angle(_ step: Int) -> Double {
        -sweep + 2 * sweep * Double(min(max(step, 0), last)) / Double(last)
    }

    /// The step for a pointer `x` right of and `y` below the knob's middle. Under the knob, between 11 and 0, it stays at
    /// the end it is on, so a turn past the end never jumps to the other one.
    public static func step(x: Double, y: Double, from current: Int) -> Int {
        guard hypot(x, y) > 4 else { return current }
        let turn = atan2(x, -y) * 180 / .pi
        if abs(turn) > sweep { return current * 2 > last ? last : 0 }
        let step = Int(((turn + sweep) / (2 * sweep) * Double(last)).rounded())
        return abs(step - current) > last - 3 ? current : step
    }

    // MARK: The card

    public static let card = CGSize(width: 236, height: 268)
    public static let cardCorner: CGFloat = 22
    public static let inset: CGFloat = 12
    public static let swatch: CGFloat = 18
    public static let ringGap: CGFloat = 2.5
    /// The knob's part of the card, under the strip of swatches.
    public static var faceHeight: CGFloat { card.height - 3 * inset - (swatch + inset) }
    public static let knob: CGFloat = 96
    /// The ticks' middle, from the knob's middle.
    public static let tickRadius: CGFloat = 67
    /// The knob turning to a step and the ring moving to a swatch: arc.net's spring for its theme control.
    public static let spring: (response: Double, damping: Double) = (0.245, 0.865)
}
