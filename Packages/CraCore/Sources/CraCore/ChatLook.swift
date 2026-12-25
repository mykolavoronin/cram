import CoreGraphics
import Foundation

/// A chat's page, in points: a column of text with the field at its foot. The numbers are measured from Elena's recording and
/// screenshots of Dia (25 Dec 2026, 2 px to the point; the recording at 46 frames a second), except where they say otherwise.
public enum ChatLook {
    /// The field's width in a full tab and its distance from a pane's edge. The words stand `textInset` further in, in line
    /// with what is typed.
    public static let columnWidth: CGFloat = 632, sideInset: CGFloat = 15, textInset: CGFloat = 17, topInset: CGFloat = 28
    /// Between a question (with the line under it) and its answer, and before the next question.
    public static let answerGap: CGFloat = 12, turnGap: CGFloat = 18
    public static let body: CGFloat = 14, small: CGFloat = 12, code: CGFloat = 12.5, greeting: CGFloat = 22
    public static let headings: [CGFloat] = [19, 17, 15]
    public static let lineSpacing: CGFloat = 6, paragraphSpacing: CGFloat = 12, itemSpacing: CGFloat = 5, indent: CGFloat = 20
    public static let codeInset: CGFloat = 12, codeRadius: CGFloat = 8

    /// The person's words stand in a bubble at the right, as wide as they need up to this share of the column. One line makes
    /// it a pill. Under it, the time and Copy while the pointer is there.
    public static let bubbleShare: CGFloat = 0.84, bubbleInset = CGSize(width: 24, height: 19), bubbleRadius: CGFloat = 27
    public static let metaHeight: CGFloat = 37
    /// Actions under an answer, and the line over it with the room to the first words.
    public static let actionSide: CGFloat = 24, actionsGap: CGFloat = 12, workedHeight: CGFloat = 37, problemGap: CGFloat = 8

    /// The steps under that line, once it is pressed: how far apart they stand, and the chevron beside the line.
    public static let stepSpacing: CGFloat = 6, chevron = CGSize(width: 4, height: 8), chevronGap: CGFloat = 8, chevronLine: CGFloat = 1.5

    /// The field: one line high until more is typed, then up to `fieldLines`.
    public static let fieldRadius: CGFloat = Design.Radius.field, fieldInset: CGFloat = 8, fieldBottom: CGFloat = 15, fieldLines = 8
    public static let chipHeight: CGFloat = 26, buttonSide: CGFloat = 32, buttonGap: CGFloat = 4, pillHeight: CGFloat = 32, pillGap: CGFloat = 8

    /// How much of the space's colour is in the page's ground and in the bubble. Dark paper takes the field a little lighter.
    public static let groundTint: CGFloat = 0.07, bubbleTint: CGFloat = 0.32, darkLift: CGFloat = 0.07

    /// Three dots in a small capsule while an answer is on its way. Each hops up once a beat, a little after the one before,
    /// and is darker at the top.
    public static let dot: CGFloat = 7, dotGap: CGFloat = 4, dotsSize = CGSize(width: 60, height: 34)
    public static let dotLift: CGFloat = 4, dotBeat: Double = 1.1, dotDelay: Double = 0.09, dotShade: CGFloat = 0.25
    /// Up, at the top, on its way down, back: parts of the beat. The rest of it the dot rests.
    public static let dotTimes: [Double] = [0, 0.09, 0.2, 0.36, 1]
    /// How far the capsule sinks as it makes way for the answer.
    public static let dotsSink: CGFloat = 11

    /// A question sent: it leaves the field as wide as the field, is its own width after a tenth of a second or so
    /// (`Design.Motion.quick`), and rises to its place on this spring while its colour comes in.
    public static let send = Design.Spring(response: 0.49, damping: 1), sendTint: Double = 0.3

    /// How far any other new row comes up from, and how close to the end counts as reading along. Cram's own.
    public static let rise: CGFloat = 14, following: CGFloat = 48

    /// A chat opened beside a page takes this share of the pair.
    public static let paneShare: Double = 0.36

    public static func inset(width: CGFloat) -> CGFloat { max(sideInset, (width - columnWidth) / 2) }
    public static func heading(_ level: Int) -> CGFloat { headings[min(max(level, 1), headings.count) - 1] }

    /// One frame of the page following an answer down: a part of the way that is the same at any frame rate.
    public static func follow(from: CGFloat, to: CGFloat, elapsed: Double) -> CGFloat {
        let left = to - from
        guard abs(left) > 0.5 else { return to }
        return from + left * CGFloat(1 - exp(-max(0, elapsed) * 14))
    }

    /// A tool's word for how hard its model thinks, as the menu says it.
    public static func effort(_ word: String) -> String {
        switch word {
        case "minimal": L10n.tr("Minimal")
        case "low": L10n.tr("Low")
        case "medium": L10n.tr("Medium")
        case "high": L10n.tr("High")
        case "xhigh": L10n.tr("Extra High")
        case "max": L10n.tr("Maximum")
        default: word.prefix(1).uppercased() + word.dropFirst()
        }
    }
}
