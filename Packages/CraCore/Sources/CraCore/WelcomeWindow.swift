import CoreGraphics
import Foundation

/// The welcome window's rules: who sees it, where its picture and mark stand on each page, what the keys do, and the
/// short tour (Elena, 25 Dec 2026: an impressive opening that turns into the setup, with the keyboard all the way).
/// In the window's points (928 × 544, origin top left), as `FirstLaunchIntro`.
public enum WelcomeWindow {
    // MARK: - Who sees it

    /// What the window is open for.
    public enum Purpose: Equatable, Sendable {
        /// A new Mac: the opening, the setup steps, then the tour for whoever wants it.
        case firstRun
        /// The opening and the tour, no setup: Help ▸ Welcome to Cra, and once after the update that brought them.
        case welcome
        /// Import from another browser alone.
        case importOnly
    }

    /// Whether this launch shows the opening and the tour to someone who was here before them: once, and only when they
    /// opened the app themselves (not for a link, a web app or an update while away). `introPlayed` says that their first
    /// launch had the earlier, silent intro. A copy set up by hand or with Reduce Motion on has the Help menu's row.
    public static func showsAtLaunch(_ launch: LaunchStart.Launch, onboarded: Bool, introPlayed: Bool, seen: Bool) -> Bool {
        launch == .opened && onboarded && introPlayed && !seen
    }

    // MARK: - Where things stand

    /// How the window is shared between the picture and the words.
    public enum Page: Equatable, Sendable {
        /// The picture fills the window: the cover and the last page.
        case whole
        /// The words' column on the left, the picture on the right: the setup steps.
        case step
        /// The same with a narrower column, for the tour's small browser.
        case tour
    }

    public static let size = CGSize(width: 928, height: 544)

    /// The column's width: the picture starts there.
    public static func column(_ page: Page) -> CGFloat {
        switch page {
        case .whole: 0
        case .step: 496
        case .tour: 388
        }
    }

    /// The mark: in the middle over the picture, small in the column's corner beside the words. Import alone has none.
    public static func mark(_ page: Page) -> CGRect {
        page == .whole ? FirstLaunchIntro.coverMark : CGRect(x: 30, y: 12, width: 30, height: 30)
    }

    /// The picture draws aside and the mark flies to its corner, in one curve.
    public static let turn: Double = 0.85
    /// The step's words wait this long the first time, until the picture has mostly gone, then come in.
    public static let wordsAfterTurn: Double = 0.4
    public static let wordsIn: Double = 0.5
    /// A step's own art fades over this.
    public static let artFade: Double = 0.45
    /// Whatever still sounds goes quiet over this when the window closes.
    public static let hush: Double = 0.4

    /// The tour's small browser, on the picture.
    public static let demo = CGRect(x: 424, y: 78, width: 468, height: 388)

    // MARK: - The keys

    /// An arrow's direction, y down.
    public enum Arrow: Equatable, Sendable { case left, right, up, down }

    /// The choice an arrow moves to, by where the choices stand: the nearest that way, one straight ahead before one to
    /// the side. Without a choice yet, the first in reading order. Nil: nothing to choose from.
    public static func choice<ID: Hashable>(from current: ID?, _ arrow: Arrow, in choices: [(id: ID, frame: CGRect)]) -> ID? {
        guard let from = choices.first(where: { $0.id == current }) else {
            return choices.min { ($0.frame.midY.rounded(), $0.frame.minX) < ($1.frame.midY.rounded(), $1.frame.minX) }?.id
        }
        let sideways = arrow == .left || arrow == .right
        var best: (id: ID, cost: CGFloat)?
        for c in choices where c.id != from.id {
            let dx = c.frame.midX - from.frame.midX, dy = c.frame.midY - from.frame.midY
            let ahead: CGFloat = switch arrow {
            case .left: -dx
            case .right: dx
            case .up: -dy
            case .down: dy
            }
            guard ahead > 6 else { continue }
            // Left and right stay on their row; up and down may shift a column.
            let cost = ahead + abs(sideways ? dy : dx) * (sideways ? 4 : 0.6)
            if best.map({ cost < $0.cost }) ?? true { best = (c.id, cost) }
        }
        return best?.id ?? from.id
    }

    // MARK: - How far along

    /// The setup's parts, for the short line under the buttons: importing is one part, however many steps it takes.
    public enum Part: Int, CaseIterable, Sendable { case browser, privacy, importing, favorites, look }

    public static func progress(_ part: Part) -> Double { Double(part.rawValue + 1) / Double(Part.allCases.count) }
    public static func progress(_ chapter: Chapter) -> Double { Double(chapter.rawValue + 1) / Double(Chapter.allCases.count) }

    // MARK: - The tour

    /// The tour's three pages, each tried by hand in a small browser.
    public enum Chapter: Int, CaseIterable, Sendable {
        /// Clear puts Recents away.
        case clear
        /// A tab dragged onto another makes one tab of two pages.
        case together
        /// The chat answers about the pages in the tab.
        case chat

        public var next: Chapter? { Chapter(rawValue: rawValue + 1) }
        /// The mark's colour the picture takes.
        public var colour: String {
            switch self {
            case .clear: LightWaves.markColours[3]
            case .together: LightWaves.markColours[2]
            case .chat: LightWaves.markColours[0]
            }
        }
    }

    /// Where a row on its way to the search button is, `p` from 0 to 1: it swings out to the right and in to the button.
    public static func flight(from a: CGPoint, to b: CGPoint, _ p: Double) -> CGPoint {
        let e = FirstLaunchIntro.ease(p), q = 1 - e
        let mid = CGPoint(x: max(a.x, b.x) + 70, y: (a.y + b.y) / 2 - 20)
        return CGPoint(x: q * q * a.x + 2 * e * q * mid.x + e * e * b.x, y: q * q * a.y + 2 * e * q * mid.y + e * e * b.y)
    }
}

/// The welcome window's own sizes and strengths, for the views that draw it.
public enum WelcomeLook {
    /// The words over the picture: their top, the greeting, the line under it, the last page's title.
    public static let helloTop: CGFloat = 206
    public static let hello: CGFloat = 60
    public static let line: CGFloat = 18
    public static let outro: CGFloat = 48
    /// The tour's title and words.
    public static let chapterTitle: CGFloat = 36
    public static let chapterText: CGFloat = 15
    public static let chapterWidth: CGFloat = 316
    /// A step's part starts this far to the right, one after the other.
    public static let partShift: CGFloat = 16
    public static let partStagger: Double = 0.055
    /// A key drawn on a button: its size, corner, text and strength over the button's own text colour. The size and the way
    /// Continue gets ready are Twofold's, so the two apps' first launches feel alike.
    public static let keySize = CGSize(width: 26, height: 24)
    public static let keyCorner: CGFloat = 7
    public static let keyGlyph: CGFloat = 14
    public static let keyText: CGFloat = 11
    /// Continue is pale while its step arrives, then fills in, and a ring spreads from it now and then.
    public static let ready: Double = 0.35
    public static let readyRing: CGFloat = 14
    public static let readyRingEvery: Double = 2.8
    public static let readyRingStrength: Double = 0.3
    public static let keyFill: Double = 0.14
    /// The ring round the choice the arrows are on, and its distance.
    public static let ringWidth: CGFloat = 2
    public static let ringGap: CGFloat = 3

    /// The small browser in the tour, with the app's own corners and text (Design; docs/design-system.md).
    public static let demoCorner: CGFloat = Design.Radius.window
    public static let demoPaneCorner: CGFloat = Design.Radius.pageCard
    /// The panes' room inside the window, and between two of them.
    public static let demoMargin: CGFloat = 5
    public static let demoRowCorner: CGFloat = Design.Radius.tile
    public static let demoRow: CGFloat = 30
    public static let demoSide: CGFloat = 150
    public static let demoText: CGFloat = Design.TypeSize.tooltip
    public static let demoSmall: CGFloat = Design.TypeSize.caption
    public static let demoTitle: CGFloat = 20
    public static let demoBubble: CGFloat = 13
    public static let demoIcon: CGFloat = 9
    public static let demoShadow: CGFloat = 22
    /// How much of the chapter's colour the small browser and a message in it have.
    public static let demoTint: Double = 0.18
    public static let demoBubbleTint: Double = 0.20
    /// A tab that is being dragged, in its own place.
    public static let demoLifted: Double = 0.35
    /// The ring round what to press: its strength at its widest, and one breath in.
    public static let nudge: Double = 0.45
    public static let nudgeBeat: Double = 0.8
    /// Clear's rows leave for the search button one after the other.
    public static let flight: Double = 0.42
    public static let flightStagger: Double = 0.07
    /// The pointer that shows how: the way to its place, the press, and the drag.
    public static let pointerMove: Double = 0.65
    public static let pointerPress: Double = 0.13
    public static let pointerDrag: Double = 0.6
    /// The chat thinks this long, then its words come in one after the other.
    public static let think: Double = 1.25
    public static let word: Double = 0.045
    /// From one step to the next.
    public static let stepFade: Double = 0.28
    public static let wordFade: Double = 0.3

    /// The line under the buttons that says how far along it is.
    public static let progress = CGRect(x: 32, y: 525, width: 84, height: 3)
}
