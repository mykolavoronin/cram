import CoreGraphics

/// The mark of an Autopilot task at the end of its tab's row, in points, after Elena's recording of Dia (25 Dec 2026, at 181 s):
/// three dots in a small pill, a wave running through them, that draw together into one dot when the task asks something.
public enum TaskMarkLook {
    public static let pill = CGSize(width: 22, height: 15)
    public static let dot: CGFloat = 3, gap: CGFloat = 2.5
    /// The one dot that stays.
    public static let single: CGFloat = 7
    /// One wave through the three, how much later each starts, and how faint they get between.
    public static let beat = 1.1, lag = 0.16, low: Float = 0.3

    /// The three dots' centres in the pill.
    public static var centres: [CGPoint] {
        (0..<3).map { CGPoint(x: pill.width / 2 + CGFloat($0 - 1) * (dot + gap), y: pill.height / 2) }
    }
}

/// The page a new Autopilot task or a new repeating task is written on, in points, after the same recording (at 150 and 154 s):
/// a drawing, what it is for in two lines, and the field at the page's foot.
public enum AutopilotStartLook {
    public static let picture = CGSize(width: 110, height: 88), title: CGFloat = 20, textWidth: CGFloat = 340
    public static let pictureGap: CGFloat = 14, titleGap: CGFloat = 6, offersGap: CGFloat = 20
    /// The words under the field's place say what is missing, this far over it.
    public static let problemGap: CGFloat = 10
    /// How much later the title and then the rest follow the drawing in.
    public static let stagger = 0.06

    /// The card that asks, in the field's place.
    public static let cardInset: CGFloat = 16, icon: CGFloat = 32, iconGap: CGFloat = 12, line: CGFloat = 4
    public static let box: CGFloat = 10, boxHeight: CGFloat = 200, rowGap: CGFloat = 14, buttonHeight: CGFloat = 30, buttonGap: CGFloat = 8
    /// A card can come up under a pointer that was about to press Stop: a click allows nothing this soon after.
    public static let armsAfter: Double = 0.6
}
