import CoreGraphics
import CraCore
import Foundation
import Testing

/// The welcome window: the opening, the setup it turns into, and the tour (Elena, 25 Dec 2026).
struct WelcomeWindowTests {
    @Test func someoneWhoWasHereBeforeSeesItOnce() {
        #expect(WelcomeWindow.showsAtLaunch(.opened, onboarded: true, introPlayed: true, seen: false))
        #expect(!WelcomeWindow.showsAtLaunch(.opened, onboarded: true, introPlayed: true, seen: true))
        // A new Mac gets it as its onboarding.
        #expect(!WelcomeWindow.showsAtLaunch(.firstRun, onboarded: false, introPlayed: false, seen: false))
        // Not in the way of a link, a web app, or an update that installed itself.
        for launch in [LaunchStart.Launch.forLink, .forWebApp, .automaticUpdate] {
            #expect(!WelcomeWindow.showsAtLaunch(launch, onboarded: true, introPlayed: true, seen: false))
        }
        // A data folder set up by hand, as the tests' is.
        #expect(!WelcomeWindow.showsAtLaunch(.opened, onboarded: true, introPlayed: false, seen: false))
    }

    @Test func seenIsSavedAndStaysOnThisMac() throws {
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).welcomeSeen == false)
        var s = AppSettings()
        s.welcomeSeen = true
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s)).welcomeSeen)
        #expect(UsageStats.unreportedSettings.contains("welcomeSeen"))
    }

    @Test func thePictureDrawsAsideAndTheMarkGoesToTheCorner() {
        #expect(WelcomeWindow.column(.whole) == 0)
        // The steps' column (32 + 440) fits beside the picture, and the tour's browser stands on it.
        #expect(WelcomeWindow.column(.step) >= 472)
        #expect(WelcomeWindow.demo.minX > WelcomeWindow.column(.tour) && WelcomeWindow.demo.maxX < WelcomeWindow.size.width)
        #expect(WelcomeWindow.mark(.whole) == FirstLaunchIntro.coverMark)
        #expect(abs(WelcomeWindow.mark(.whole).midX - WelcomeWindow.size.width / 2) < 0.5)
        #expect(WelcomeWindow.mark(.step) == WelcomeWindow.mark(.tour) && WelcomeWindow.mark(.step).maxX < WelcomeWindow.column(.tour))
    }

    /// Two columns of cards and a wide row under them.
    static let grid: [(id: String, frame: CGRect)] = [
        ("b", CGRect(x: 225, y: 0, width: 215, height: 80)), ("a", CGRect(x: 0, y: 0, width: 215, height: 80)),
        ("c", CGRect(x: 0, y: 90, width: 215, height: 80)), ("d", CGRect(x: 225, y: 90, width: 215, height: 80)),
        ("wide", CGRect(x: 0, y: 190, width: 440, height: 52)),
    ]

    @Test(arguments: [("a", WelcomeWindow.Arrow.right, "b"), ("a", .down, "c"), ("b", .down, "d"), ("d", .left, "c"), ("d", .down, "wide"),
                      ("wide", .up, "c"), ("b", .left, "a"), ("a", .left, "a"), ("a", .up, "a"), ("wide", .down, "wide")])
    func arrowsMoveByWhereTheChoicesStand(from: String, arrow: WelcomeWindow.Arrow, to: String) {
        #expect(WelcomeWindow.choice(from: from, arrow, in: Self.grid) == to)
    }

    @Test func theFirstArrowPicksTheFirstChoice() {
        #expect(WelcomeWindow.choice(from: nil, .down, in: Self.grid) == "a")
        // One that went away with its step counts as none.
        #expect(WelcomeWindow.choice(from: "gone", .right, in: Self.grid) == "a")
        #expect(WelcomeWindow.choice(from: "a", .right, in: [(id: String, frame: CGRect)]()) == nil)
    }

    @Test func theTourHasThreeShortChapters() {
        #expect(WelcomeWindow.Chapter.clear.next == .together && WelcomeWindow.Chapter.together.next == .chat)
        #expect(WelcomeWindow.Chapter.chat.next == nil)
        #expect(WelcomeWindow.Chapter.allCases.allSatisfy { LightWaves.markColours.contains($0.colour) })
    }

    @Test func aClearedRowFliesToTheSearchButton() {
        let a = CGPoint(x: 20, y: 200), b = CGPoint(x: 130, y: 20)
        #expect(WelcomeWindow.flight(from: a, to: b, 0) == a && WelcomeWindow.flight(from: a, to: b, 1) == b)
        #expect(WelcomeWindow.flight(from: a, to: b, 0.5).x > (a.x + b.x) / 2, "it swings out to the right")
    }

    @Test func theLineGrowsToItsEnd() {
        let parts = WelcomeWindow.Part.allCases.map { WelcomeWindow.progress($0) }
        #expect(parts == parts.sorted() && parts.first! > 0 && parts.last == 1)
        #expect(WelcomeWindow.progress(WelcomeWindow.Chapter.clear) > 0 && WelcomeWindow.progress(WelcomeWindow.Chapter.chat) == 1)
    }
}
