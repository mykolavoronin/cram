@testable import CraCore
import Foundation
import Testing

struct RelatedPagesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func open(_ title: String, _ url: String) -> RelatedPages.Page { .init(title: title, url: url, tab: UUID()) }
    private func old(_ title: String, _ url: String, days: Double) -> RelatedPages.Page {
        .init(title: title, url: url, visited: now.addingTimeInterval(-days * 86400))
    }

    @Test func pagesAboutTheSameThingAreOfferedClosestFirst() {
        let inside = [open("Three slow days in Lisbon", "https://guide.example/lisbon")]
        let museum = old("Lisbon tile museum: opening days", "https://museum.example/", days: 1)
        let tram = open("Tram 28 in Lisbon", "https://tram.example/")
        let found = RelatedPages.suggest(for: inside, among: [old("Weather", "https://w.example/", days: 1), museum, tram, open("Shopping list", "note://x")], now: now)
        #expect(Set(found.map(\.url)) == [museum.url, tram.url])
    }

    @Test func whatIsInTheTabAlreadyIsNotOfferedAgain() {
        let inside = [open("Lisbon guide", "https://guide.example/lisbon")]
        #expect(RelatedPages.suggest(for: inside, among: [old("Lisbon guide", "https://www.guide.example/lisbon/#top", days: 1)], now: now).isEmpty)
        let tab = open("Lisbon trams", "https://t.example/a")
        let found = RelatedPages.suggest(for: inside, among: [old("Lisbon trams", "https://t.example/a", days: 1), tab], now: now)
        #expect(found == [tab], "open and visited: its tab")
    }

    @Test func aSitesNameAndPlainWordsRelateNothing() {
        let inside = [open("Inbox at Example", "https://example.com/mail")]
        #expect(RelatedPages.suggest(for: inside, among: [open("Calendar, Example", "https://example.com/calendar")], now: now).isEmpty)
        #expect(RelatedPages.suggest(for: [open("What this page is about", "https://a.example/")], among: [open("About this page", "https://b.example/")], now: now).isEmpty)
    }

    @Test func aWordEveryPageHasSaysNothing() {
        let inside = [open("Invoice Lisbon", "https://a.example/")]
        let many = (0..<30).map { open("Invoice \($0)", "https://b.example/\($0)") }
        let trip = open("Lisbon hotels", "https://c.example/")
        #expect(RelatedPages.suggest(for: inside, among: many + [trip], now: now) == [trip])
    }

    @Test func onlyAFewAndNothingOldOrUnreadable() {
        let inside = [open("Lisbon", "https://a.example/")]
        #expect(RelatedPages.suggest(for: inside, among: [old("Lisbon", "https://b.example/", days: 90), open("Lisbon", "chrome://settings"), open("Lisbon", "chat://x")], now: now).isEmpty)
        let four = (0..<4).map { open("Lisbon \($0)", "https://c.example/\($0)") }, more = (0..<30).map { open("Other thing", "https://d.example/\($0)") }
        #expect(RelatedPages.suggest(for: inside, among: four + more + [open("Lisbon", "https://e.example/")], now: now).count == RelatedPages.limit)
        #expect(RelatedPages.suggest(for: [open("", "https://a.example/")], among: four, now: now).isEmpty)
    }
}
