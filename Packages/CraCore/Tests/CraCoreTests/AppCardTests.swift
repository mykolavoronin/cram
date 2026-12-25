import CoreGraphics
import CraCore
import Foundation
import Testing

/// What a favorite's hover card shows of its app (AppCard).
struct AppCardTests {
    @Test func aSongComesFromTheMediaSession() throws {
        let media = NowPlayingMedia(title: "Song", artist: "", album: "Album", artwork: [.init(src: "https://a.test/s.jpg", sizes: "64x64"),
                                                                                         .init(src: "https://a.test/l.jpg", sizes: "300x300")])
        let song = try #require(AppCard.Song(media, playing: true, hasPrevious: false, hasNext: true, pixels: 112))
        #expect(song == AppCard.Song(title: "Song", artist: "Album", artwork: "https://a.test/l.jpg", playing: true, hasNext: true))
        #expect(song.buttons.map(\.kind) == [.previous, .play, .next])
        #expect(song.buttons.map(\.enabled) == [false, true, true])
        #expect(song.buttons[1].help == "Pause" && song.buttons[1].symbol == "pause.fill")
        var paused = song
        paused.playing = false
        #expect(paused.buttons[1].help == "Play")
        #expect(AppCard.Song(nil, playing: true, hasPrevious: true, hasNext: true, pixels: 112) == nil)
        #expect(AppCard.Song(NowPlayingMedia(), playing: true, hasPrevious: true, hasNext: true, pixels: 112) == nil, "no song named: the plain card")
    }

    @Test func onlyTelegramsWebAppIsRead() {
        #expect(TelegramCard.isTelegram("https://web.telegram.org/a/"))
        #expect(TelegramCard.isTelegram("https://web.telegram.org/k/#-100"))
        #expect(!TelegramCard.isTelegram("https://telegram.org/"))
        #expect(!TelegramCard.isTelegram("https://web.telegram.org.example.com/"))
        #expect(TelegramCard.isTelegram("http://127.0.0.1:80/x", alsoHosts: ["127.0.0.1"]))
    }

    @Test func chatsAreReadAndCheckedAgain() {
        let json = ##"[{"link":"#-1001","name":"Team","line":"Ada: done","count":"3"},{"link":"javascript:x","name":"Bad","line":"","count":"1"},{"link":"#1');x('","name":"Bad","line":"","count":"1"}]"##
        #expect(TelegramCard.parse(json) == [AppCard.Chat(link: "#-1001", name: "Team", line: "Ada: done", count: "3")])
        #expect(TelegramCard.parse("").isEmpty && TelegramCard.parse("{}").isEmpty)
        #expect(TelegramCard.open("#-1001")?.contains("'#-1001'") == true)
        #expect(TelegramCard.open("#1');x('") == nil)
    }

    @Test func chatRowsTakeTheButtonsPlace() {
        #expect(AppCardMetrics.height(plain: 108, chats: 3) == 197)
        let rows = (0..<3).map { AppCardMetrics.chatFrame($0, of: 3, width: 200) }
        #expect(rows[2] == CGRect(x: 8, y: 8, width: 184, height: 42))
        #expect(rows[0].maxY == 134 && rows[0].minY == rows[1].maxY, "the first on top, one under the other")
    }
}
