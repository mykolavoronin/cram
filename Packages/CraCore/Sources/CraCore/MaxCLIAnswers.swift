import Foundation

/// What each Max feature asks a tool for (`MaxCLI`), with the fields and guides Apple's model gets for the same feature
/// (the `@Generable` types beside each service).
public enum MaxCLIAnswer {
    public struct TidyTabs: Decodable, Sendable {
        public struct Assignment: Decodable, Sendable {
            public let tab: Int
            public let group: String
        }
        public let assignments: [Assignment]
        public static let schema = MaxSchema.object([.init("assignments", .array(.object([
            .init("tab", .integer("The tab's id")),
            .init("group", .string("The name of the tab's group: the topic, trip, task or project it shares with other tabs, in one to three words")),
        ]), "One assignment for every tab, in the tabs' order"))])
    }

    public struct TidyTitle: Decodable, Sendable {
        public let filtered: String
        public let rewritten: String
        public static let schema = MaxSchema.object([
            .init("filtered", .string("The title translated and filtered to remove the cruft. No word limit.")),
            .init("rewritten", .string("The title rewritten in 1-3 words")),
        ])
    }

    public struct GroupName: Decodable, Sendable {
        public let name: String
        public static let schema = MaxSchema.object([
            .init("name", .string("The folder's name: the topic, trip, task or project its tabs share, in one to three words")),
        ])
    }

    public struct GroupEmoji: Decodable, Sendable {
        public let emoji: String
        public static let schema = MaxSchema.object([.init("emoji", .string("One emoji that fits the tab titles"))])
    }

    public struct GroupColor: Decodable, Sendable {
        public let color: String
        public static func schema(_ candidates: [String]) -> MaxSchema {
            .object([.init("color", .choice(candidates, "The one color that best fits the tabs"))])
        }
    }

    public struct FileName: Decodable, Sendable {
        public let newName: String
        public static let schema = MaxSchema.object([.init("newName", .string("The new filename"))])
    }

    public struct ShortTitle: Decodable, Sendable {
        public let title: String
        public static let schema = MaxSchema.object([.init("title", .string("The shorter title, alone"))])
    }

    public struct IconKeywords: Decodable, Sendable {
        public let keywords: [String]
        public static func schema(maximum: Int) -> MaxSchema {
            .object([.init("keywords", .array(.string("One word"),
                                              "One to \(maximum) short English words for what the folder's icon could show"))])
        }
    }

    public struct IconSymbols: Decodable, Sendable {
        public let symbols: [String]
        public static func schema(_ candidates: [String], maximum: Int) -> MaxSchema {
            .object([.init("symbols", .array(.choice(candidates, "A symbol's name"),
                                             "One to \(maximum) symbols that fit the folder, the best first"))])
        }
    }

    public struct Searches: Decodable, Sendable {
        public struct Search: Decodable, Sendable {
            public let query: String
            public let count: Int
        }
        public let title: String
        /// An `InstantLinks.Format`'s raw value.
        public let format: String
        public let searches: [Search]
        public static let schema = MaxSchema.object([
            .init("title", .string("A short name for the results, in Title Case")),
            .init("format", .choice(["tab", "folder", "split"], "split only if asked for a split or left and right, folder only if asked for a folder, otherwise tab")),
            .init("searches", .array(.object([
                .init("query", .string("The search words, short, in the user's language")),
                .init("count", .integer("How many results to open, 1 to 10: the number the user asks for, otherwise 1")),
            ]), "The Google searches; usually one, four at most")),
        ])
    }

    public struct Preview: Decodable, Sendable {
        public struct Detail: Decodable, Sendable {
            public let label: String
            public let icon: String
            public let info: String
        }
        public let blocked: Bool
        public let userQuestion: String?
        public let quickSummary: String?
        public let details: [Detail]
        public static let schema = MaxSchema.object([
            .init("blocked", .boolean("Does this page ask the user to enable Javascript or complete a security check before accessing the content?")),
            .init("userQuestion", .optionalString("1-word question to focus the rest of the answer card upon; based on the User search query in the request. Null when no search query is supplied.")),
            .init("quickSummary", .optionalString("3-8 words the user is most likely to want to know, beyond the page's title. Provide a fact or opinion, not just a title.")),
            .init("details", .array(.object([
                .init("label", .string("e.g. \"Price:\", \"Story:\", \"Solution 1:\", \"Highlights:\", \"Criticism:\"")),
                .init("icon", .string("Relevant SF Symbol systemName, e.g. \"fork.knife\"")),
                .init("info", .string("5-10 word summary, extremely concise")),
            ]), "2-4 key points, solutions or items.")),
        ])
    }

    public struct PageAnswer: Decodable, Sendable {
        public let excerpts: [String]
        public let answer: String
        public let keyAnswer: String?
        public static let schema = MaxSchema.object([
            .init("excerpts", .array(.string("One sentence, copied exactly"), "Up to four. First select only unchanged PAGE SOURCE sentences answering CURRENT QUESTION, including punctuation. Empty if the source does not answer; never unrelated quotes or background facts.")),
            .init("answer", .string("Directly answer CURRENT QUESTION, not a previous question. Plain text in the requested language; allow summaries/translations. Identify background guesses.")),
            .init("keyAnswer", .optionalString("Optional bold hint copied exactly from answer, preserving accents, punctuation and case. Prefer a decisive number/name; null if no suitable phrase.")),
        ])
    }

    public struct PagePoints: Decodable, Sendable {
        public let points: [String]
        public static func schema(_ guide: String, maximum: Int) -> MaxSchema {
            .object([.init("points", .array(.string("One point"), "One to \(maximum). \(guide)"))])
        }
    }

    public struct PagePlain: Decodable, Sendable {
        public let answer: String
        public static let schema = MaxSchema.object([.init("answer", .string("The answer in plain text"))])
    }

    // Notify Me's (PageWatchModel).

    public struct WatchCondition: Decodable, Sendable {
        public let number: String
        public let kind: String
        public let amount: String
        public let asksAbout: String
        public static let schema = MaxSchema.object([
            .init("number", .string("The number the sentence is about, in one or two words, such as price, stock count or temperature; empty when the sentence is not about a number")),
            .init("kind", .choice(["fallsBelowAnAmount", "risesAboveAnAmount", "goesDown", "goesUp", "notAboutANumber"], "What the number has to do")),
            .init("amount", .string("The amount the sentence names, copied as written, such as $300 or 150 Euro; empty when it names none")),
            .init("asksAbout", .choice(["aPrice", "aDiscountOrSaving", "somethingElse"], "A price is what something costs; a discount or saving is how much is taken off a price, as in 30% off")),
        ])
    }

    public struct WatchQuestion: Decodable, Sendable {
        public let question: String
        public static let schema = MaxSchema.object([
            .init("question", .string("The sentence turned into one short yes-or-no question about the page as it is now, in the sentence's language, keeping every name, size, colour, place, kind and amount it gives")),
        ])
    }

    public struct WatchAmounts: Decodable, Sendable {
        public let before: String
        public let after: String
        public static let schema = MaxSchema.object([
            .init("before", .string("The number as it is written in the LINES REMOVED, copied exactly; empty when they do not show it")),
            .init("after", .string("The number as it is written in the LINES ADDED, copied exactly; empty when they do not show it")),
        ])
    }

    public struct WatchEvidence: Decodable, Sendable {
        public let line: Int
        public static let schema = MaxSchema.object([
            .init("line", .integer("The number of the one line that best answers yes to QUESTION, or 0 when no line does")),
        ])
    }

    public struct WatchLine: Decodable, Sendable {
        public let answer: String
        public static let schema = MaxSchema.object([.init("answer", .choice(["yes", "no", "theLineDoesNotSay"], "The answer to QUESTION"))])
    }

    public struct WatchChange: Decodable, Sendable {
        public let summary: String
        public let check: String
        public let matches: Bool
        public static let schema = MaxSchema.object([
            .init("summary", .string("One short sentence, under twenty words, saying what changed on the page and naming the detail, such as the new price or date")),
            .init("check", .string("Under fifteen words: what WHAT TO LOOK FOR asks for, and whether the changed lines show exactly that")),
            .init("matches", .boolean("True only when the added or removed lines show what WHAT TO LOOK FOR asks about: that it has happened, or for any change, meaningful content rather than noise")),
        ])
    }
}
