import CraCore
import Foundation
import Testing

/// Reader reading its article aloud (not in Arc: Safari's Listen to Page): the order, the speeds, the voice, the script.
struct ReaderListeningTests {
    @Test func theArticleIsReadBlockByBlockAndStopsAtItsEnd() {
        var l = ReaderListening(blocks: ["Title", "One", "Two"])
        #expect(l.current == nil && l.state == .stopped)
        l.toggle()
        #expect(l.current == "Title" && l.state == .reading)
        l.finished(0)
        #expect(l.current == "One")
        l.finished(0)
        #expect(l.current == "One", "a late answer for a block already read changes nothing")
        l.toggle()
        #expect(l.state == .paused && l.current == "One", "paused, its place is kept")
        l.toggle()
        l.finished(1)
        l.finished(2)
        #expect(l.state == .stopped && l.current == nil && l.index == 0)
        l.toggle()
        #expect(l.current == "Title", "read again, it starts over")
        l.stop()
        l.finished(0)
        #expect(l.state == .stopped, "stopped, a voice's last word starts nothing")
    }

    @Test func anArticleWithNothingToReadStaysStopped() {
        var l = ReaderListening(blocks: [])
        l.toggle()
        #expect(l.state == .stopped)
        #expect(ReaderListening.blocks(json: "not json") == [])
        #expect(ReaderListening.blocks(json: #"["A","B"]"#) == ["A", "B"])
    }

    @Test func speedsAreTheOnesOffered() {
        #expect(ReaderListening.speed(saved: nil) == 1)
        #expect(ReaderListening.speed(saved: 1.5) == 1.5)
        #expect(ReaderListening.speed(saved: 9) == 1)
        #expect(ReaderListening.speeds.map { ReaderListening.speedTitle($0, locale: Locale(identifier: "en_US")) }
            == ["0.75×", "1×", "1.25×", "1.5×", "1.75×", "2×"])
        let rates = ReaderListening.speeds.map { ReaderListening.rate($0, normal: 0.5) }
        #expect(rates == rates.sorted() && rates[1] == 0.5 && rates.allSatisfy { (0.3...0.65).contains($0) })
    }

    @Test func theBestVoiceForTheArticlesLanguageReads() {
        func v(_ id: String, _ language: String, _ quality: Int = 1) -> ReaderListening.Voice { .init(id: id, language: language, quality: quality) }
        let voices = [v("samantha", "en-US"), v("fred", "en-US"), v("daniel", "en-GB"), v("monica", "es-ES"), v("tingting", "zh-CN"), v("sinji", "zh-HK", 3)]
        func pick(_ language: String, _ preferred: String = "en-US", _ standard: String? = nil, _ more: [ReaderListening.Voice] = []) -> String? {
            ReaderListening.voice(for: language, among: voices + more, preferred: preferred, standard: standard)
        }
        #expect(pick("en", "en-US", "samantha") == "samantha")
        #expect(pick("en", "en_GB", "samantha") == "daniel", "the person's own region")
        #expect(pick("en", "en-GB", "samantha", [v("ava", "en-US", 3)]) == "ava", "a finer voice first")
        #expect(pick("es") == "monica", "the article's language, not the Mac's")
        #expect(pick("zh-Hans") == "tingting", "never Cantonese for Mandarin")
        #expect(pick("is") == nil, "no voice speaks it")
    }

    #if canImport(WebKit)
    @Test @MainActor func theReadersPageIsReadInOrderAndMarked() async throws {
        let article = ReaderArticle(title: "Lighthouses", byline: "Ada", site: "gazette.example", html: """
            <p>One<br>line.</p><pre>let x = 1</pre><h2>The keepers</h2>
            <ul><li>First <a href="https://a.example">link</a><ul><li>Inner</li></ul></li></ul>
            <blockquote><p>Quoted.</p></blockquote><table><tr><td><p>Cell</p></td></tr></table><p> </p>
            """, text: "One line.")
        let page = try await FixturePage.load(html: article.page(), base: nil)
        let json = try #require(try await page.evaluate(ReaderListening.blocksScript) as? String)
        #expect(ReaderListening.blocks(json: json) == ["Lighthouses", "One line.", "The keepers", "First link", "Inner", "Quoted."])
        func marked() async throws -> String? {
            try await page.evaluate("[...document.querySelectorAll('[data-listening]')].map(e => e.textContent.trim()).join('|')") as? String
        }
        _ = try await page.evaluate(ReaderListening.markScript(2, reduceMotion: true) + "; 0")
        #expect(try await marked() == "The keepers")
        _ = try await page.evaluate(ReaderListening.markScript(5, reduceMotion: false) + "; 0")
        #expect(try await marked() == "Quoted.")
        _ = try await page.evaluate(ReaderListening.markScript(nil, reduceMotion: true) + "; 0")
        #expect(try await marked() == "")
    }
    #endif
}
