import Foundation

/// A chat with one of the person's own AI tools (not in Arc; after Dia's): a page of its own in a tab, or a pane beside the
/// page it is about. Each is one JSON file, `Chats/<id>.json` in the data folder; the sidebar row only points at it.
/// What is sent and how an answer comes back is `MaxChat`.
public struct Chat: Codable, Equatable, Identifiable, Sendable {
    /// The address a chat's tab holds: `chat://<id>`. The page area shows the chat there.
    public static let scheme = "chat"
    public static let folderName = "Chats"
    /// The SF Symbol its row shows where a page's has its icon.
    public static let symbol = "bubble.left.and.text.bubble.right"

    /// The pages that go along with a question.
    public enum Reads: String, Codable, CaseIterable, Sendable { case page, allTabs, nothing }

    public struct Turn: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public var role: MaxChat.Message.Role
        public var text: String
        /// An answer: how long it took, and whether the person stopped it.
        public var seconds: Double?
        public var stopped: Bool
        /// The pages that went along with a question, by name.
        public var pages: [String]
        /// When a question was asked.
        public var date: Date?
        /// A question that is an Autopilot task: its run (AutopilotRun).
        public var run: UUID?
        /// What Autopilot did for this answer, under "Worked for".
        public var steps: [AutopilotRun.Step]
        /// The connected apps that were read for an answer.
        public var apps: [ConnectedApp.ID]

        public init(id: UUID = UUID(), _ role: MaxChat.Message.Role, _ text: String, seconds: Double? = nil, stopped: Bool = false,
                    pages: [String] = [], date: Date? = nil, run: UUID? = nil, steps: [AutopilotRun.Step] = [], apps: [ConnectedApp.ID] = []) {
            (self.id, self.role, self.text, self.seconds, self.stopped, self.pages, self.date) = (id, role, text, seconds, stopped, pages, date)
            (self.run, self.steps, self.apps) = (run, steps, apps)
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
            role = try c.decode(MaxChat.Message.Role.self, forKey: .role)
            text = try c.decode(String.self, forKey: .text)
            seconds = try c.decodeIfPresent(Double.self, forKey: .seconds)
            stopped = try c.decodeIfPresent(Bool.self, forKey: .stopped) ?? false
            pages = try c.decodeIfPresent([String].self, forKey: .pages) ?? []
            date = try c.decodeIfPresent(Date.self, forKey: .date)
            run = try? c.decodeIfPresent(UUID.self, forKey: .run)
            steps = (try? c.decodeIfPresent([AutopilotRun.Step].self, forKey: .steps)) ?? []
            // An app a newer Cram knows is left out.
            apps = (try c.decodeIfPresent([String].self, forKey: .apps) ?? []).compactMap(ConnectedApp.ID.init)
        }
    }

    public let id: UUID
    public var turns: [Turn]
    public var reads: Reads
    /// Attached by the person; they go along with every question until taken off.
    public var files: [ChatFile]
    /// The tab it was opened beside: Open Chat there finds this one again.
    public var tab: UUID?

    public init(id: UUID = UUID(), turns: [Turn] = [], reads: Reads = .page, files: [ChatFile] = [], tab: UUID? = nil) {
        (self.id, self.turns, self.reads, self.files, self.tab) = (id, turns, reads, files, tab)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        turns = try c.decodeIfPresent([Turn].self, forKey: .turns) ?? []
        reads = (try? c.decodeIfPresent(Reads.self, forKey: .reads)) ?? .page
        files = try c.decodeIfPresent([ChatFile].self, forKey: .files) ?? []
        tab = try c.decodeIfPresent(UUID.self, forKey: .tab)
    }

    // MARK: Its address and file

    public static func url(_ id: UUID) -> String { "\(scheme)://\(id.uuidString)" }

    public static func id(fromURL url: String) -> UUID? {
        guard url.hasPrefix("\(scheme)://") else { return nil }
        return UUID(uuidString: String(url.dropFirst(scheme.count + 3)))
    }

    public static func fileName(_ id: UUID) -> String { "\(id.uuidString).json" }

    /// The chat a file in `Chats` holds; nil for anything else someone put there.
    public static func id(fromFileName name: String) -> UUID? {
        guard name.hasSuffix(".json") else { return nil }
        return UUID(uuidString: String(name.dropLast(5)))
    }

    // MARK: What it says

    public static let titleLimit = 80

    /// A chat is named by its first question.
    public var title: String {
        let first = turns.first { $0.role == .person }?.text.split(whereSeparator: \.isNewline).first
        let text = first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return text.isEmpty ? L10n.tr("New Chat") : String(text.prefix(Self.titleLimit))
    }

    /// The conversation as the tool gets it, the newest question last. Nil when no question waits for an answer.
    public var messages: [MaxChat.Message]? {
        guard turns.last?.role == .person else { return nil }
        return turns.filter { !$0.text.isEmpty }.map { .init($0.role, $0.text) }
    }

    /// A new question. Blank ones are none.
    @discardableResult
    public mutating func ask(_ text: String, pages: [String] = [], at date: Date? = nil) -> Bool {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return false }
        turns.append(Turn(.person, question, pages: pages, date: date))
        return true
    }

    /// What came as the answer, whole or stopped. With nothing in it the question waits on, to be tried again.
    public mutating func answer(_ text: String, seconds: Double, stopped: Bool = false, apps: [ConnectedApp.ID] = []) {
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, turns.last?.role == .person else { return }
        turns.append(Turn(.answer, answer, seconds: seconds, stopped: stopped, apps: apps))
    }

    /// The task the chat waits for: its run, until `report` says how that ended.
    public var openRun: UUID? { turns.last?.role == .person ? turns.last?.run : nil }

    /// An Autopilot task is given in this chat. One before it that never got its end makes room.
    public mutating func give(_ task: String, run: UUID, at date: Date) {
        if openRun != nil { turns.removeLast() }
        turns.append(Turn(.person, task.trimmingCharacters(in: .whitespacesAndNewlines), date: date, run: run))
    }

    /// The task ended: what it found, or why it found nothing, with its steps. False when this chat doesn't wait for `run`.
    @discardableResult
    public mutating func report(_ run: AutopilotRun) -> Bool {
        guard let outcome = run.outcome, openRun == run.id else { return false }
        let why = outcome == .done || outcome == .stopped ? nil : run.problem.map(AutopilotWords.problem) ?? AutopilotWords.outcome(outcome)
        let said = outcome == .done && run.answer.isEmpty ? AutopilotWords.outcome(outcome) : run.answer
        turns.append(Turn(.answer, [why, said].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n"),
                          seconds: run.worked, stopped: outcome == .stopped, steps: run.steps))
        return true
    }

    /// Takes the last answer back, for Try Again.
    public mutating func dropLastAnswer() {
        if turns.last?.role == .answer { turns.removeLast() }
    }

    /// The line over an answer: "Worked for 4 seconds". Nothing for a quick one.
    public static func worked(_ seconds: Double?) -> String? {
        guard let seconds, seconds >= 2 else { return nil }
        let whole = Int(seconds.rounded())
        if whole >= 60 { return AutopilotWords.worked(TimeInterval(whole)) }
        return L10n.plural("Worked for %lld seconds", whole)
    }
}

/// Which pages go along with a question.
public enum ChatPages {
    public struct Tab: Equatable, Sendable {
        public let id: UUID
        public let url: String
        public let title: String
        public init(id: UUID, url: String, title: String) { (self.id, self.url, self.title) = (id, url, title) }
    }

    /// The most tabs Read All Open Tabs takes, nearest first.
    public static let limit = 12

    /// `beside`: what is in the chat's tab, folded panes too; `home`: the tab it was opened beside, when that is not in it;
    /// `open`: the space's tabs in sidebar order. Web pages and notes can be read. The chat reads the whole of its tab.
    public static func read(_ reads: Chat.Reads, beside: [Tab], home: Tab?, open: [Tab]) -> [Tab] {
        let near = (beside + [home].compactMap { $0 }).filter(canRead)
        switch reads {
        case .nothing: return []
        case .page: return Array(near.prefix(limit))
        case .allTabs:
            var seen = Set<UUID>()
            return Array((near + open.filter(canRead)).filter { seen.insert($0.id).inserted }.prefix(limit))
        }
    }

    private static func canRead(_ tab: Tab) -> Bool { AskOnPageContent.supportsURL(tab.url) || Note.id(fromURL: tab.url) != nil }

    /// The chip over the field: the page's name, or how many tabs go along.
    public static func label(_ pages: [Tab]) -> String? {
        guard let first = pages.first else { return nil }
        return pages.count == 1 ? (first.title.isEmpty ? first.url : first.title) : L10n.plural("%lld tabs", pages.count)
    }

    /// The words over an empty chat: they name the page or note it reads, as Dia's do, or say that it reads several. A long
    /// title is cut, since the greeting is set large.
    public static func greeting(_ pages: [Tab]) -> String {
        guard let name = label(pages) else { return L10n.tr("What’s on your mind?") }
        guard pages.count == 1 else { return L10n.tr("Ask about what you’re reading") }
        guard name.count > nameLimit else { return L10n.tr("Ask about \(name)") }
        // At a word's end where it has one.
        let cut = name.prefix(nameLimit), words = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
        return L10n.tr("Ask about \(words + "…")")
    }

    private static let nameLimit = 48

    /// What an empty chat offers to ask.
    public static func suggestions(_ reads: Chat.Reads, pages: Int) -> [String] {
        if pages > 1 { return [L10n.tr("Compare these tabs"), L10n.tr("Summarize all of them"), L10n.tr("Which one should I read first?")] }
        if pages == 1 { return [L10n.tr("Summarize this page"), L10n.tr("What are the key points?"), L10n.tr("Explain it simply")] }
        return [L10n.tr("Help me write something"), L10n.tr("Explain something to me"), L10n.tr("Give me ideas")]
    }
}

/// Which tool answers a chat. The person's pick for the chat first, then the tool Max runs on. With neither the chat asks,
/// so no page goes to a company nobody picked.
public enum ChatEngine {
    public static func pick(chosen: MaxEngine?, max: MaxEngine, installed: Set<MaxEngine>) -> MaxEngine? {
        [chosen, max].compactMap { $0 }.first { $0 != .appleIntelligence && installed.contains($0) }
    }
}

/// The command bar's Ask row: what is typed goes to a chat instead of a search.
public enum ChatAsk {
    public static let rowID = "askChat"
    public static let actionID = "openChat"

    /// Where the row stands: first when the text reads as a question to a chat, so Return asks; otherwise after the search.
    /// Nil for an address or an empty bar, or with no tool on this Mac to answer.
    public static func rowIndex(query: String, looksLikeURL: Bool, canAnswer: Bool, rowCount: Int) -> Int? {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAnswer, !looksLikeURL, !text.isEmpty else { return nil }
        if readsAsQuestion(text) { return 0 }
        // A single word is a search or a site; the row would only push a tab out.
        return words(text).count > 1 ? min(2, rowCount) : nil
    }

    /// Words that ask, and words that tell a chat what to do, in the languages Cram's chat is likely to meet first.
    private static let asking: Set<String> = [
        "what", "why", "how", "who", "when", "where", "which", "should", "could", "can", "does", "do", "is", "are",
        "que", "quoi", "pourquoi", "comment", "qui", "quand", "quel", "quelle", "est-ce",
        "was", "warum", "wie", "wer", "wann", "welche", "welcher",
        "qué", "cómo", "cuándo", "quién", "cuál",
        "що", "чому", "як", "хто", "коли", "де", "який", "яка", "які", "чи",
    ]
    private static let telling: Set<String> = [
        "summarize", "summarise", "explain", "rewrite", "compare", "translate", "brainstorm", "draft",
        "résume", "explique", "compare", "traduis", "zusammenfassen", "erkläre", "vergleiche", "übersetze",
        "resume", "explica", "compara", "traduce", "підсумуй", "поясни", "порівняй", "переклади",
    ]

    /// A question mark at the end, a word that tells a chat what to do with something after it, or a whole sentence that
    /// begins as a question: "how tall" stays a search, "how do I keep basil alive" asks.
    public static func readsAsQuestion(_ text: String) -> Bool {
        let words = words(text)
        guard let first = words.first else { return false }
        if let last = text.last(where: { !$0.isWhitespace }), "?？؟".contains(last) { return words.count > 1 }
        if telling.contains(first) { return words.count > 1 }
        return asking.contains(first) && words.count > 4
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.contains(where: \.isLetter) }
    }
}
