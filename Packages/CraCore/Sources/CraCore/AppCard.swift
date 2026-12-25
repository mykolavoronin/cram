import CoreGraphics
import Foundation

/// What a favorite's or pinned tab's hover card shows of the app in it (Elena, 25 Dec 2026: "integration with other apps …
/// like Telegram or Spotify"): the song a tab plays, or the chats waiting in Telegram. It is read from the tab's own page
/// when the pointer rests on it, from what the page already shows. Nothing is fetched, kept or logged, and a tab with no
/// page loaded, or nothing to say, gets the plain card (TabHoverCard).
public enum AppCard: Equatable, Sendable {
    case song(Song)
    case chats([Chat])

    /// The song the tab's media session names: Spotify, YouTube Music, Apple Music, SoundCloud and any other page that does.
    public struct Song: Equatable, Sendable {
        public var title: String
        public var artist: String
        public var artwork: String?
        public var playing: Bool
        public var hasPrevious: Bool
        public var hasNext: Bool

        public init(title: String, artist: String = "", artwork: String? = nil, playing: Bool, hasPrevious: Bool = false, hasNext: Bool = false) {
            self.title = title
            self.artist = artist
            self.artwork = artwork
            self.playing = playing
            self.hasPrevious = hasPrevious
            self.hasNext = hasNext
        }

        /// nil while the page names no song: a video or a ding without a media session.
        public init?(_ media: NowPlayingMedia?, playing: Bool, hasPrevious: Bool, hasNext: Bool, pixels: Int) {
            guard let media, !media.title.isEmpty else { return nil }
            self.init(title: media.title, artist: media.artist.isEmpty ? media.album : media.artist,
                      artwork: media.artworkURL(forPixels: pixels), playing: playing, hasPrevious: hasPrevious, hasNext: hasNext)
        }

        /// The card's buttons, in the cells the tab's own would take.
        public var buttons: [TabHoverCard.Slot] {
            [.init(kind: .previous, enabled: hasPrevious, symbol: "backward.end.fill", help: L10n.tr("Previous Track")),
             .init(kind: .play, enabled: true, symbol: playing ? "pause.fill" : "play.fill", help: playing ? L10n.tr("Pause") : L10n.tr("Play")),
             .init(kind: .next, enabled: hasNext, symbol: "forward.end.fill", help: L10n.tr("Next Track"))]
        }
    }

    public struct Chat: Equatable, Sendable, Decodable {
        /// The chat's address in the page: "#-1001234".
        public var link: String
        public var name: String
        public var line: String
        /// As the page writes it: "3", "1.2K".
        public var count: String

        public init(link: String, name: String, line: String, count: String) {
            (self.link, self.name, self.line, self.count) = (link, name, line, count)
        }
    }
}

/// Telegram's two web apps, whose chat lists the card reads (class names from their source, github.com/Ajaxy/telegram-tt and
/// github.com/morethanwords/tweb, Oct 2026). When a list changes its markup the card is the plain one.
public enum TelegramCard {
    public static let most = 4

    public static func isTelegram(_ url: String, alsoHosts: Set<String> = []) -> Bool {
        guard let host = URLComponents(string: url)?.host?.lowercased() else { return false }
        return host == "web.telegram.org" || alsoHosts.contains(host)
    }

    /// Run in the page's isolated world: the chats of its list that have a count and aren't muted, in its order, as JSON.
    public static let script = """
    (() => {
      const clean = t => (t || '').replace(/\\s+/g, ' ').trim();
      const text = (row, picks) => { for (const p of picks) { const e = row.querySelector(p); const t = clean(e && e.textContent); if (t) return t; } return ''; };
      const chats = [];
      for (const row of document.querySelectorAll('a.chatlist-chat, .ListItem.Chat')) {
        const k = row.matches('a.chatlist-chat');
        if (k ? row.classList.contains('is-muted') : row.querySelector('.info-row .icon-muted')) continue;
        const badge = k ? row.querySelector('.dialog-subtitle-badge-unread') : row.querySelector('.subtitle .chat-badge-transition');
        const count = (clean(badge && badge.textContent).match(/^\\d[\\d.,]*[KM]?/) || [''])[0];
        const anchor = k ? row : row.querySelector('a[href*="#"]');
        const link = anchor ? (anchor.getAttribute('href') || '').replace(/^[^#]*/, '') : '';
        const name = text(row, k ? ['.user-title', '.dialog-title'] : ['.title h3', '.title']);
        const subtitle = row.querySelector(k ? '.dialog-subtitle' : '.subtitle');
        const line = clean(subtitle && subtitle.firstElementChild && subtitle.firstElementChild !== badge ? subtitle.firstElementChild.textContent : '');
        if (!count || !link || !name || chats.some(c => c.link === link)) continue;
        chats.push({ link, name: name.slice(0, 120), line: line.slice(0, 200), count });
        if (chats.length === \(most)) break;
      }
      return JSON.stringify(chats);
    })()
    """

    public static func parse(_ json: String) -> [AppCard.Chat] {
        guard let data = json.data(using: .utf8), let chats = try? JSONDecoder().decode([AppCard.Chat].self, from: data) else { return [] }
        return Array(chats.filter { isLink($0.link) && !$0.name.isEmpty && !$0.count.isEmpty }.prefix(most))
    }

    /// A chat's address within the page, and nothing that could be more than that.
    static func isLink(_ link: String) -> Bool {
        link.hasPrefix("#") && link.count > 1 && link.count <= 200
            && link.dropFirst().unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "-_@?=&/.%".unicodeScalars.contains($0)) }
    }

    /// Opens the chat in the page: a click on its row, else its address. nil for a link that isn't one.
    public static func open(_ link: String) -> String? {
        guard isLink(link) else { return nil }
        return """
        (() => { const link = '\(link)';
          const a = [...document.querySelectorAll('a.chatlist-chat, .ListItem.Chat a[href*="#"]')].find(a => (a.getAttribute('href') || '').endsWith(link));
          if (a) { for (const t of ['mousedown', 'mouseup', 'click']) a.dispatchEvent(new MouseEvent(t, { bubbles: true, cancelable: true, view: window })); }
          else location.hash = link;
          return ''; })()
        """
    }
}

/// The app part of the hover card, in the card's own measures (TabHoverCardMetrics). Cra's.
public enum AppCardMetrics {
    public static let artwork: CGFloat = 40, artworkCorner: CGFloat = 6, artworkGap: CGFloat = 10
    /// The song's and artist's lines, their middles below the card's top.
    public static let songMidY: CGFloat = 25, artistMidY: CGFloat = 43
    /// The chats: rows under the name and the site, in the buttons' place.
    public static let chatRow: CGFloat = 42, chatInset: CGFloat = 8, chatPad: CGFloat = 6, chatCorner: CGFloat = 7
    public static let chatName: CGFloat = 12, chatLine: CGFloat = 11, countSize: CGFloat = 10, countHeight: CGFloat = 16
    /// A row for each thing in a tab of several: its icon's card, and how strong one folded away shows.
    public static let partIcon: CGFloat = 20, foldedPart: CGFloat = 0.6
    /// How often an open card reads its app again.
    public static let refresh: Double = 1
    /// How long the chats read are kept once nothing reads them again.
    public static let keep: Double = 3

    /// The card's height with `chats` rows in place of its buttons.
    public static func height(plain: CGFloat, chats: Int) -> CGFloat {
        plain - TabHoverCardMetrics.buttonHeight + CGFloat(chats) * chatRow
    }

    /// The `index`th chat's row, from the card's bottom left corner; the first is on top.
    public static func chatFrame(_ index: Int, of count: Int, width: CGFloat) -> CGRect {
        CGRect(x: chatInset, y: TabHoverCardMetrics.buttonInset + CGFloat(count - 1 - index) * chatRow, width: width - 2 * chatInset, height: chatRow)
    }
}
