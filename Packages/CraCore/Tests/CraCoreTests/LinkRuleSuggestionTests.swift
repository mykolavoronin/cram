import CraCore
import Foundation
import Testing

/// The route offered after a site's tabs move to another space (after Dia's Link Rules).
struct LinkRuleSuggestionTests {
    private let work = UUID()

    private func offer(_ urls: [String], routes: [LinkRoute] = [], on: Bool = true,
                       offered: Set<LinkRuleSuggestion> = []) -> LinkRuleSuggestion? {
        var s = AppSettings()
        s.linkRoutes = routes
        s.suggestLinkRules = on
        return LinkRuleSuggestion.offer(moved: urls, to: work, settings: s, offered: offered)
    }

    @Test func aSitesTabsOfferItsHost() throws {
        let rule = try #require(offer(["https://www.github.com/a", "https://github.com/b?c=d"]))
        #expect(rule.host == "github.com" && rule.space == work)
        #expect(rule.route.match == .host && rule.route.text == "github.com" && rule.route.destination == .space(work))
    }

    /// Accepted, the route sends the site's links to the space, and the same move offers nothing more.
    @Test func theAcceptedRuleRoutesTheSite() throws {
        let rule = try #require(offer(["https://github.com/a"]))
        var s = AppSettings()
        s.linkRoutes = [.googleMeet, rule.route]
        #expect(s.destination(forExternalURL: "https://github.com/other/page") == .space(work))
        #expect(s.destination(forExternalURL: "https://gist.github.com/x") == s.defaultLinkDestination)
        #expect(offer(["https://github.com/a"], routes: s.linkRoutes) == nil)
    }

    @Test(arguments: [
        [], ["https://github.com/a", "https://linear.app/b"], ["https://github.com", "about:blank"], ["cra://settings"],
        ["http://localhost:3000/"], ["http://127.0.0.1:8080/x"], ["http://printer.local/"], ["http://intranet/"], ["http://[::1]/"],
        ["https://a-very-long-name-that-would-not-fit-in-a-toast.example.com/"],
    ])
    func otherMovesOfferNothing(urls: [String]) {
        #expect(offer(urls) == nil)
    }

    /// Any route that matches is a decision made already, to another place too.
    @Test func aSiteWithARouteOffersNothing() {
        #expect(offer(["https://meet.google.com/abc"], routes: [.googleMeet]) == nil)
        #expect(offer(["https://github.com/a"], routes: [LinkRoute(match: .contains, text: "github", destination: .littleWindowInUse)]) == nil)
    }

    @Test func eachRuleIsOfferedOnce() throws {
        let rule = try #require(offer(["https://github.com/a"]))
        #expect(offer(["https://github.com/b"], offered: [rule]) == nil)
        #expect(offer(["https://linear.app/b"], offered: [rule]) != nil)
    }

    @Test func theSettingTurnsItOffAndIsKept() throws {
        #expect(offer(["https://github.com/a"], on: false) == nil)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).suggestLinkRules)
        var off = AppSettings()
        off.suggestLinkRules = false
        #expect(try !JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(off)).suggestLinkRules)
        #expect(UsageStats.reportedSettings.contains("suggestLinkRules"))
    }
}

/// Open folders on cards comes on once (after Dia, Elena 25 Dec 2026).
struct GroupCardsAdoptionTests {
    @Test func settingsFromBeforeTurnOnOnceAndStayOffAfter() throws {
        var s = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"folderCards": false}"#.utf8))
        #expect(!s.folderCards, "loading alone changes nothing")
        let turned = s.adoptGroupCards()
        #expect(turned)
        #expect(s.folderCards)
        s.folderCards = false
        var again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        let twice = again.adoptGroupCards()
        #expect(!twice)
        #expect(!again.folderCards, "turned off by the person, it stays off")
    }

    /// The mark is each Mac's own; the switch syncs.
    @Test func theMarkStaysOnItsMac() {
        var here = AppSettings()
        _ = here.adoptGroupCards()
        #expect(!here.forSync().groupCardsAdopted && here.forSync().folderCards)
        #expect(here.applyingSynced(AppSettings()).groupCardsAdopted)
        #expect(!AppSettings().applyingSynced(here).groupCardsAdopted)
        #expect(UsageStats.unreportedSettings.contains("groupCardsAdopted"))
    }

    /// Tab card on hover comes on the same way.
    @Test func theTabCardComesOnOnceToo() throws {
        var s = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        let turned = s.adoptTabHoverCard()
        #expect(turned && s.tabHoverCard)
        s.tabHoverCard = false
        var again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        let twice = again.adoptTabHoverCard()
        #expect(!twice && !again.tabHoverCard, "turned off by the person, it stays off")
        #expect(!s.forSync().tabHoverCardAdopted && s.applyingSynced(AppSettings()).tabHoverCardAdopted)
        #expect(UsageStats.unreportedSettings.contains("tabHoverCardAdopted"))
    }

    /// Dia's 5 pt round the page card comes once too, and only over Arc's 10: a margin the person moved stays.
    @Test func diasMarginComesOnce() throws {
        var s = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        let moved = s.adoptDiaMargin()
        #expect(moved && s.pageMargin == 5)
        s.pageMargin = 10
        var again = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        let twice = again.adoptDiaMargin()
        #expect(!twice && again.pageMargin == 10, "set back by the person, it stays")
        var own = AppSettings()
        own.pageMargin = 3
        _ = own.adoptDiaMargin()
        #expect(own.pageMargin == 3)
        #expect(!s.forSync().diaMarginAdopted && s.applyingSynced(AppSettings()).diaMarginAdopted)
        #expect(UsageStats.unreportedSettings.contains("diaMarginAdopted"))
    }
}
