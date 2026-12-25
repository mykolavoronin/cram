import CoreGraphics
import Foundation

/// A chat's page, in points: a column of text on the page's paper with the field at its foot (the mockup of 25 Dec 2026).
public enum ChatLook {
    public static let columnWidth: CGFloat = 680, sideInset: CGFloat = 18, topInset: CGFloat = 28
    /// Between a question and its answer, and before the next question.
    public static let answerGap: CGFloat = 16, turnGap: CGFloat = 28
    public static let body: CGFloat = 14, small: CGFloat = 12, code: CGFloat = 12.5, greeting: CGFloat = 22
    public static let headings: [CGFloat] = [19, 17, 15]
    public static let lineSpacing: CGFloat = 4, paragraphSpacing: CGFloat = 10, itemSpacing: CGFloat = 5, indent: CGFloat = 20
    public static let codeInset: CGFloat = 12, codeRadius: CGFloat = 8

    /// The person's words stand in a bubble at the right, as wide as they need up to this share of the column.
    public static let bubbleShare: CGFloat = 0.84, bubbleInset = CGSize(width: 14, height: 9), bubbleRadius: CGFloat = 16
    /// Actions under an answer, and the line over it.
    public static let actionsHeight: CGFloat = 28, workedHeight: CGFloat = 24, problemGap: CGFloat = 8

    /// The field: one line high until more is typed, then up to `fieldLines`.
    public static let fieldRadius: CGFloat = 18, fieldInset: CGFloat = 10, fieldBottom: CGFloat = 14, fieldLines = 8
    public static let chipHeight: CGFloat = 26, buttonSide: CGFloat = 28, pillHeight: CGFloat = 32, pillGap: CGFloat = 8

    /// Three dots while an answer is on its way.
    public static let dot: CGFloat = 6, dotGap: CGFloat = 5, dotBeat: Double = 1.1, dotLow: Float = 0.25

    /// How far a new message comes up from, and how close to the end counts as reading along.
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
