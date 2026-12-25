import Foundation

/// The command bar's search for files on the Mac (Elena, 25 Dec 2026, not in Arc), which Twofold answers: "files" or
/// "twofold" then Tab, as "%" Tab searches the open tabs. Only then does Cra ask for files, never while someone types
/// an address, and the answers are for the person at the bar only: no page, model or agent gets them.
public enum FileSearch {
    public static let name = L10n.tr("Files")
    /// Twofold's own limit on searched text is longer; no file name needs more.
    public static let longestQuery = 200

    /// The typed text offers the scope: the scope's name in English or in Cra's language, or the app's.
    public static func isOffered(by query: String) -> Bool {
        let typed = query.trimmingCharacters(in: .whitespaces)
        return ["files", "twofold", name].contains { typed.compare($0, options: .caseInsensitive) == .orderedSame }
    }

    /// The one line Twofold's helper reads. Nil with nothing to look for.
    public static func request(_ query: String, limit: Int) -> Data? {
        let text = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestQuery))
        guard !text.isEmpty else { return nil }
        let fields: [String: Any] = ["op": "search", "query": text, "limit": max(1, min(limit, 200))]
        guard let line = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes]) else { return nil }
        return line + Data([10])
    }

    public struct File: Equatable, Sendable {
        public let path: String
        public let name: String

        public init(path: String, name: String) {
            self.path = path
            self.name = name
        }

        /// The folder it is in, the home folder as "~".
        public func folder(home: String) -> String {
            let folder = (path as NSString).deletingLastPathComponent
            guard !home.isEmpty, home != "/" else { return folder }
            if folder == home { return "~" }
            return folder.hasPrefix(home + "/") ? "~" + folder.dropFirst(home.count) : folder
        }
    }

    public enum Answer: Equatable, Sendable {
        /// Everything found so far: each takes the place of the one before.
        case files([File])
        case done
        case failed(String)
    }

    /// One line of the helper's answer. Nil for one Cra doesn't know, which a newer Twofold may send.
    public static func answer(_ line: Data) -> Answer? {
        guard let fields = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return nil }
        if let error = fields["error"] as? String { return .failed(error) }
        if let items = fields["items"] as? [[String: Any]] {
            var seen = Set<String>()
            return .files(items.compactMap { item in
                guard let path = item["path"] as? String, path.hasPrefix("/"), path != "/", seen.insert(path).inserted else { return nil }
                let name = (item["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (path as NSString).lastPathComponent
                return File(path: path, name: name)
            })
        }
        return fields["done"] as? Bool == true ? .done : nil
    }

    /// The rows that stay while the next answer is on its way: only files the new text still names, so Return straight
    /// after typing never opens one found for something else.
    public static func stays(_ name: String, for query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        return !words.isEmpty && words.allSatisfy { name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
