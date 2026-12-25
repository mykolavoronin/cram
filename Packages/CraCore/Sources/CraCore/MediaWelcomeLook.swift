import CoreGraphics

/// The Library's first visit to Media: the card that asks before Cra reads any folder. Arc's own (#2418) had a pink and
/// blue glow, a gradient button and rows of placeholders; Elena found it too colorful (25 Dec 2026). It is drawn as the
/// rest of the Library is: the space's inks on a row's fill, laid out as the empty pages are, with Arc's drawing of two
/// photographs. The files bring the color.
public enum MediaWelcomeLook {
    /// The card's outline and room at its sides: a Library row's.
    public static let cardCorner: CGFloat = 12
    public static let cardInset: CGFloat = 8
    public static let cardWidth: CGFloat = 288
    public static let padding: CGFloat = 20

    public static let iconSide: CGFloat = 52
    public static let iconInk: CGFloat = 0.45
    public static let titleSize: CGFloat = 15
    public static let bodySize: CGFloat = 13
    public static let noteSize: CGFloat = 11

    public static let buttonHeight: CGFloat = 36
    public static let buttonTitleSize: CGFloat = 13
    public static let closeSide: CGFloat = 24
    public static let closeSize: CGFloat = 11

    /// How wide the card is in a list `width` points wide.
    public static func width(in width: CGFloat) -> CGFloat { max(0, min(cardWidth, width - 2 * cardInset)) }

    /// The card's fill on a dark space: above a hovered row's 7 %, which hardly showed over so large an area.
    public static let cardWhiteDark = 0.1
    /// The privacy line is the smallest text here, so it is stronger than the Library's secondary text.
    public static let noteInk: CGFloat = 0.75
}
