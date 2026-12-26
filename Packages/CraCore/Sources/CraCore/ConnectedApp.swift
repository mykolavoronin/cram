import Foundation

/// An app the chat can read for an answer (not in Arc; after Dia's connected tools). Cram opens the app's own search or
/// overview page unseen, in the profile that is signed in to it, and reads what it lists. No password, cookie or key is
/// taken out of the browser, and nothing is clicked. The AI tool names an app and words to search for; the address is
/// always built here, on the app's own site.
public struct ConnectedApp: Equatable, Identifiable, Sendable {
    public enum ID: String, Codable, CaseIterable, Sendable { case gmail, calendar, drive, github, jira, confluence, telegram, spotify }

    public let id: ID
    /// The product's own name, the same in every language.
    public let name: String
    /// Where a person signs in, and whose icon it wears.
    public let address: String

    public static let all: [ConnectedApp] = [
        .init(id: .gmail, name: "Gmail", address: "https://mail.google.com/"),
        .init(id: .calendar, name: "Google Calendar", address: "https://calendar.google.com/"),
        .init(id: .drive, name: "Google Drive", address: "https://drive.google.com/"),
        .init(id: .github, name: "GitHub", address: "https://github.com/"),
        .init(id: .jira, name: "Jira", address: "https://id.atlassian.com/"),
        .init(id: .confluence, name: "Confluence", address: "https://id.atlassian.com/"),
        .init(id: .telegram, name: "Telegram", address: "https://web.telegram.org/"),
        .init(id: .spotify, name: "Spotify", address: "https://open.spotify.com/"),
    ]

    public static func app(_ id: ID) -> ConnectedApp { all.first { $0.id == id }! }

    /// What it can see, for the person.
    public var sees: String {
        switch id {
        case .gmail: L10n.tr("Senders, subjects and first lines of the mail a question is about. It doesn't open mail.")
        case .calendar: L10n.tr("Titles, times and links of the events in your main calendar.")
        case .drive: L10n.tr("Names, owners and dates of your files. It doesn't open files.")
        case .github: L10n.tr("Titles and states of issues and pull requests you can see.")
        case .jira: L10n.tr("Titles and states of the issues you can see.")
        case .confluence: L10n.tr("Titles and excerpts of the pages you can see.")
        case .telegram: L10n.tr("Your latest chats in Telegram Web, each with its last message. It doesn't open chats.")
        case .spotify: L10n.tr("Your library, your home page and what a search finds. It doesn't play anything.")
        }
    }

    /// What it can see and how to search it, for the AI tool.
    var guide: String {
        switch id {
        case .gmail: "Gmail: senders, subjects and first lines of mail. search takes Gmail's own search, such as from:anna newer_than:7d; without it, the inbox."
        case .calendar: "Google Calendar: the person's events. from and to are days (2026-01-31), both included; without them, the coming week. search takes words and may be left out."
        case .drive: "Google Drive: names, owners and dates of files, not what is in them. search takes words; without it, the recent files."
        case .github: "GitHub: issues and pull requests. search takes GitHub's own search, such as is:open is:pr author:@me; without it, the person's own open pull requests."
        case .jira: "Jira: issues. search takes words; without it, the issues assigned to the person."
        case .confluence: "Confluence: pages. search takes words; without it, the overview."
        case .telegram: "Telegram: the person's latest chats, each with its last message and time. It has no search; leave search out."
        case .spotify: "Spotify: search takes words and finds songs, artists, albums and podcasts; without it, the person's library and home page."
        }
    }

    // MARK: Its site

    /// The app whose site `url` is on, and that site: the account for Google's, the company's own for Atlassian's.
    public static func visited(_ url: String) -> (id: ID, site: String)? {
        guard let u = URLComponents(string: url), u.scheme == "https", u.user == nil, u.password == nil, u.port == nil,
              let host = u.host?.lowercased() else { return nil }
        let parts = u.path.split(separator: "/").map(String.init)
        func google(_ folder: String) -> String {
            let account = parts.count > 2 && parts[0] == folder && parts[1] == "u" ? Int(parts[2]) ?? 0 : 0
            return "https://\(host)/\(folder)/u/\(max(0, account))"
        }
        switch host {
        case "mail.google.com": return (.gmail, google("mail"))
        case "calendar.google.com": return (.calendar, google("calendar"))
        case "drive.google.com": return (.drive, google("drive"))
        case "github.com": return (.github, "https://github.com")
        case "web.telegram.org":
            // Its two versions each have their own sign-in.
            return (.telegram, "https://web.telegram.org/" + (parts.first == "k" ? "k" : "a"))
        case "open.spotify.com": return (.spotify, "https://open.spotify.com")
        default:
            guard host.hasSuffix(".atlassian.net"), host.count > ".atlassian.net".count else { return nil }
            return parts.first == "wiki" ? (.confluence, "https://\(host)/wiki") : (.jira, "https://\(host)")
        }
    }

    /// The site to try when none was visited; nil when only the person knows it (Atlassian gives each company its own).
    var usualSite: String? { Self.visited(address)?.site }

    /// The page to read for `request` on `site`.
    func page(_ request: ConnectedAppRequest, site: String) -> String {
        let words = request.search
        func query(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: .init(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? ""
        }
        switch id {
        case .gmail: return site + (words.isEmpty ? "/#inbox" : "/#search/" + query(words))
        // Google's own embed, whose page asks the calendar for the events (`CalendarPreview`).
        case .calendar: return site + "/embed"
        case .drive: return site + (words.isEmpty ? "/recent" : "/search?q=" + query(words))
        case .github: return site + (words.isEmpty ? "/pulls" : "/search?type=issues&q=" + query(words))
        case .jira:
            // In quotes, so the words can't become a part of the query.
            let plain = String(words.map { $0 == "\"" || $0 == "\\" ? " " : $0 })
            let filter = words.isEmpty ? "assignee = currentUser()" : "text ~ \"\(plain)\""
            return site + "/issues/?jql=" + query(filter + " ORDER BY updated DESC")
        case .confluence: return site + (words.isEmpty ? "/home" : "/search?text=" + query(words))
        case .telegram: return site + "/"
        case .spotify: return site + (words.isEmpty ? "/" : "/search/" + query(words))
        }
    }

    /// Run in that page; answers a string, or null while there is nothing to read.
    func script(_ request: ConnectedAppRequest, now: Date, calendar: Calendar) -> String {
        guard id == .calendar else { return listScript }
        let (from, to) = request.days(now: now, calendar: calendar)
        return CalendarPreview.fetchScript(from: from, to: to, search: request.search)
    }

    /// Where the page has its lists. Until they are there, it says no more than that it loads.
    private var lists: String {
        switch id {
        case .telegram: "#LeftColumn .chat-list, #chatlist-container"
        case .spotify: "main, #Desktop_LeftSidebar_Id"
        default: "main, [role=main]"
        }
    }

    /// What shows only to someone who isn't signed in, on the sites that keep their address then.
    private var signInMark: String? {
        switch id {
        case .telegram: "#auth-qr-form, #auth-phone-number-form, #auth-pages"
        case .spotify: "[data-testid=login-button]"
        default: nil
        }
    }

    /// What the page lists, with its links.
    var listScript: String {
        """
        JSON.stringify((() => {
          if (!document.body) return null;
          const seen = selector => [...document.querySelectorAll(selector)].filter(e => e.getClientRects().length);
          let lists = seen('\(lists)');
          lists = lists.filter(e => !lists.some(other => other !== e && other.contains(e)));
          const navigation = performance.getEntriesByType('navigation')[0];
          const answer = {url: document.URL.slice(0, 8192), status: (navigation && navigation.responseStatus) || 0,
            signedOut: \(signInMark.map { "seen('\($0)').length > 0" } ?? "false"),
            text: lists.map(e => e.innerText.trim()).filter(t => t).join('\\n\\n').slice(0, \(Self.maximumUnits)), links: []};
          for (const a of lists.flatMap(e => [...e.querySelectorAll('a[href]')])) {
            if (answer.links.length >= \(Self.maximumLinks)) break;
            const name = a.innerText.trim().replace(/\\s+/g, ' ').slice(0, 200);
            if (name.length > 3 && a.host === location.host && a.href.length < 500) answer.links.push([name, a.href]);
          }
          return answer;
        })())
        """
    }
    static let maximumUnits = 24_000
    static let maximumLinks = 40
}

/// One reading the AI tool asks for: a line of its answer, `{"read":"gmail","search":"from:anna"}`.
public struct ConnectedAppRequest: Equatable, Sendable {
    public var app: ConnectedApp.ID
    public var search: String
    /// Days, `2026-01-31`, for the calendar.
    public var from: String?
    public var to: String?

    public init(_ app: ConnectedApp.ID, search: String = "", from: String? = nil, to: String? = nil) {
        (self.app, self.search, self.from, self.to) = (app, search, from, to)
    }

    static let maximumSearch = 300

    /// Nil for anything but a request for one of `apps`.
    init?(line: String, apps: [ConnectedApp]) {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
              let id = (object["read"] as? String).flatMap(ConnectedApp.ID.init), apps.contains(where: { $0.id == id }) else { return nil }
        let words = (object["search"] as? String ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        self.init(id, search: String(words.prefix(Self.maximumSearch)), from: object["from"] as? String, to: object["to"] as? String)
    }

    static let maximumDays = 92

    /// From the start of the first day to the end of the last.
    func days(now: Date, calendar: Calendar) -> (from: Date, to: Date) {
        let today = calendar.startOfDay(for: now)
        func day(_ text: String?) -> Date? {
            guard let n = text?.split(separator: "-").map({ Int($0) }), n.count == 3, let y = n[0], let m = n[1], let d = n[2],
                  (1970...2200).contains(y), (1...12).contains(m), (1...31).contains(d) else { return nil }
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            return gregorian.date(from: DateComponents(year: y, month: m, day: d))
        }
        func after(_ days: Int, _ date: Date) -> Date { calendar.date(byAdding: .day, value: days, to: date) ?? date }
        let first = day(from) ?? day(to) ?? today
        let last = max(first, day(to) ?? (day(from) == nil ? after(7, today) : first))
        return (first, min(after(1, last), after(Self.maximumDays, first)))
    }

    /// Over what was read, for the AI tool.
    var title: String {
        ConnectedApp.app(app).name + (search.isEmpty ? "" : ", search: \(search)") + (from.map { ", from \($0)" } ?? "") + (to.map { ", to \($0)" } ?? "")
    }
}

/// What came of reading an app.
public enum ConnectedAppReading: Equatable, Sendable {
    case text(String)
    /// The app showed its sign-in page.
    case signedOut
    case failed

    static let maximumAnswerBytes = 400_000

    init(_ answer: String?, app: ConnectedApp, site: String, calendar: Calendar) {
        guard let answer, answer.utf8.count <= Self.maximumAnswerBytes else { self = .failed; return }
        self = app.id == .calendar ? Self.events(answer, calendar: calendar) : Self.list(answer, site: site)
    }

    private static func events(_ answer: String, calendar: Calendar) -> Self {
        switch CalendarPreview.parse(answer) {
        case .signedOut: return .signedOut
        case .failed: return .failed
        case .events(let events):
            guard !events.isEmpty else { return .text("No events.") }
            let day = DateFormatter(), time = DateFormatter()
            for f in [day, time] { f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = calendar.timeZone }
            day.dateFormat = "EEE yyyy-MM-dd"
            time.dateFormat = "HH:mm"
            return .text(events.map { e in
                let sameDay = calendar.isDate(e.start, inSameDayAs: e.end)
                let when = e.allDay ? "all day" : "\(time.string(from: e.start)) to \(sameDay ? "" : day.string(from: e.end) + " ")\(time.string(from: e.end))"
                return ["\(day.string(from: e.start)), \(when): \(e.title)", e.meetingURL.map { "call: \($0)" }, e.link.map { "event: \($0)" }]
                    .compactMap { $0 }.joined(separator: "; ")
            }.joined(separator: "\n"))
        }
    }

    private struct List: Decodable {
        let url, text: String
        let status: Int
        let signedOut: Bool
        let links: [[String]]
    }

    private static func list(_ answer: String, site: String) -> Self {
        guard let list = try? JSONDecoder().decode(List.self, from: Data(answer.utf8)) else { return .failed }
        // Sent elsewhere: to sign in, or to the page that sells the app to someone who isn't.
        guard !list.signedOut, URL(string: list.url)?.host?.lowercased() == URL(string: site)?.host, !PageWatchPolicy.isSignIn(list.url) else { return .signedOut }
        let text = list.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard list.status < 400, !text.isEmpty else { return list.status == 401 ? .signedOut : .failed }
        let links = list.links.prefix(ConnectedApp.maximumLinks).compactMap { $0.count == 2 ? "\($0[0]): \($0[1])" : nil }
        return .text(links.isEmpty ? text : text + "\n\nLinks:\n" + links.joined(separator: "\n"))
    }
}

/// Whether a page has said all it will: these apps draw their lists after the page itself has loaded, and pass through
/// sign-in pages on the way.
struct ConnectedAppSettling {
    private var last: String?
    private var same = 0
    let app: ConnectedApp
    init(_ app: ConnectedApp) { self.app = app }

    /// True once `answer` is good to use. A page looks the same three times, half a second apart.
    mutating func isDone(_ answer: String) -> Bool {
        // The calendar's script waits by itself and answers once.
        if app.id == .calendar { return true }
        same = answer == last ? same + 1 : 1
        last = answer
        guard same >= 3, let object = (try? JSONSerialization.jsonObject(with: Data(answer.utf8))) as? [String: Any] else { return false }
        let onItsSite = (object["url"] as? String).flatMap(ConnectedApp.visited)?.id == app.id
        return !onItsSite || object["signedOut"] as? Bool == true || !(object["text"] as? String ?? "").isEmpty || (object["status"] as? Int ?? 0) >= 400
    }
}

/// Splits what an AI tool writes into the answer and the readings it asks for, while it is being written. A request is a
/// line of its own; the start of such a line waits until it is clear what it is.
struct ConnectedAppRequestFilter {
    let apps: [ConnectedApp]
    private(set) var requests: [ConnectedAppRequest] = []
    private var line = ""
    private var passes = false
    /// The fence some models put around the request.
    private var fence = ""
    private static let start = #"{"read":"#

    init(_ apps: [ConnectedApp]) { self.apps = apps }

    /// The part of the answer that `piece` completes.
    mutating func add(_ piece: String) -> String {
        guard !apps.isEmpty else { return piece }
        var out = ""
        for character in piece {
            line.append(character)
            if character.isNewline {
                let whole = endLine()
                if requests.isEmpty { out += whole }
            } else if passes {
                if requests.isEmpty { out.append(character) }
            } else if !mayBeRequest && !mayBeFence {
                passes = true
                // What follows a request was written without having read anything.
                if requests.isEmpty { out += fence + line }
                fence = ""
            }
        }
        return out
    }

    mutating func end() -> String {
        let rest = endLine() + fence
        fence = ""
        return requests.isEmpty ? rest : ""
    }

    private var mayBeRequest: Bool {
        let text = line.filter { !$0.isWhitespace }
        return text.hasPrefix(Self.start) || Self.start.hasPrefix(text)
    }

    private var mayBeFence: Bool {
        let text = line.drop { $0.isWhitespace }
        return text.hasPrefix("```") || "```".hasPrefix(text)
    }

    private mutating func endLine() -> String {
        defer { line = ""; passes = false }
        if passes { return line.last?.isNewline == true ? String(line.removeLast()) : "" }
        if let request = ConnectedAppRequest(line: line, apps: apps) {
            fence = ""
            if !requests.contains(request) { requests.append(request) }
            return ""
        }
        if fence.isEmpty, line.drop(while: \.isWhitespace).hasPrefix("```"), line.last?.isNewline == true { fence = line; return "" }
        defer { fence = "" }
        return fence + line
    }
}
