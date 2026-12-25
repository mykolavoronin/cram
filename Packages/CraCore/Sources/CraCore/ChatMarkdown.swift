import Foundation

/// An answer's Markdown as blocks of styled text, read again as each piece arrives. Marks that are still open at the end
/// style what is there so far, so no stars show up and vanish while an answer is written.
public enum ChatMarkdown {
    public struct Span: Equatable, Sendable {
        public var text: String
        public var bold = false, italic = false, code = false, struck = false
        public var link: String?
        public init(_ text: String, bold: Bool = false, italic: Bool = false, code: Bool = false, struck: Bool = false, link: String? = nil) {
            (self.text, self.bold, self.italic, self.code, self.struck, self.link) = (text, bold, italic, code, struck, link)
        }
    }

    public enum Block: Equatable, Sendable {
        case paragraph([Span])
        case heading(Int, [Span])
        /// `mark` is "•" or a number with its dot; `depth` counts from 0.
        case item(mark: String, depth: Int, [Span])
        case quote([Span])
        case code(String)
        case table([[[Span]]])
        case rule
    }

    public static func blocks(_ markdown: String) -> [Block] {
        var blocks: [Block] = [], paragraph: [String] = [], quote: [String] = [], table: [String] = []
        var code: (fence: String, lines: [String])?
        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(spans(paragraph.joined(separator: "\n")))) }
            if !quote.isEmpty { blocks.append(.quote(spans(quote.joined(separator: "\n")))) }
            if !table.isEmpty { blocks.append(tableBlock(table)) }
            (paragraph, quote, table) = ([], [], [])
        }
        for raw in markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let open = code {
                if line.hasPrefix(open.fence), line.allSatisfy({ $0 == open.fence.first }) {
                    blocks.append(.code(open.lines.joined(separator: "\n")))
                    code = nil
                } else {
                    code?.lines.append(raw)
                }
                continue
            }
            if let fence = fence(line) { flush(); code = (fence, []); continue }
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("|") {
                if table.isEmpty { flush() }
                table.append(line)
                continue
            }
            if line.hasPrefix(">") {
                if quote.isEmpty { flush() }
                quote.append(line.dropFirst().trimmingCharacters(in: .whitespaces))
                continue
            }
            if isRule(line) { flush(); blocks.append(.rule); continue }
            if let (level, text) = heading(line) { flush(); blocks.append(.heading(level, spans(text))); continue }
            let indent = raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            if let (mark, text) = item(line) { flush(); blocks.append(.item(mark: mark, depth: min(3, indent / 2), spans(text))); continue }
            // A line indented under an item goes on with it.
            if paragraph.isEmpty, quote.isEmpty, table.isEmpty, indent > 0, case .item(let mark, let depth, let before)? = blocks.last {
                blocks[blocks.count - 1] = .item(mark: mark, depth: depth, before + [Span("\n")] + spans(line))
                continue
            }
            if !quote.isEmpty || !table.isEmpty { flush() }
            paragraph.append(line)
        }
        flush()
        if let code { blocks.append(.code(code.lines.joined(separator: "\n"))) }
        return blocks
    }

    // MARK: Lines

    private static func fence(_ line: String) -> String? {
        for mark: Character in ["`", "~"] {
            let run = line.prefix { $0 == mark }
            if run.count >= 3, !line.dropFirst(run.count).contains(mark) { return String(run) }
        }
        return nil
    }

    private static func isRule(_ line: String) -> Bool {
        let marks = line.filter { !$0.isWhitespace }
        guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else { return false }
        return marks.allSatisfy { $0 == first }
    }

    private static func heading(_ line: String) -> (Int, String)? {
        let level = line.prefix { $0 == "#" }.count
        guard (1...6).contains(level), line.dropFirst(level).first == " " else { return nil }
        return (level, line.dropFirst(level).trimmingCharacters(in: .whitespaces))
    }

    private static func item(_ line: String) -> (mark: String, text: String)? {
        if let first = line.first, "-*+•".contains(first), line.dropFirst().first == " " {
            return ("•", line.dropFirst(2).trimmingCharacters(in: .whitespaces))
        }
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        let rest = line.dropFirst(digits.count)
        guard (1...4).contains(digits.count), let dot = rest.first, ".)".contains(dot), rest.dropFirst().first == " " else { return nil }
        return ("\(digits).", rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }

    private static func tableBlock(_ lines: [String]) -> Block {
        let rows = lines.map { line -> [String] in
            var cells = line.dropFirst()
            if cells.last == "|" { cells = cells.dropLast() }
            return cells.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        }
        let shown = rows.filter { row in !row.allSatisfy { !$0.isEmpty && $0.allSatisfy { "-: ".contains($0) } } }
        let width = shown.map(\.count).max() ?? 0
        return .table(shown.map { row in (0..<width).map { $0 < row.count ? spans(row[$0]) : [] } })
    }

    // MARK: Inside a line

    public static func spans(_ text: String) -> [Span] {
        let c = Array(text)
        var out: [Span] = [], style = Span(""), i = 0
        func put(_ s: String, code: Bool = false, link: String? = nil) {
            guard !s.isEmpty else { return }
            var span = style
            (span.text, span.code, span.link) = (s, code, link)
            if var last = out.last {
                let text = last.text
                last.text = s
                if last == span { out[out.count - 1].text = text + s; return }
            }
            out.append(span)
        }
        func has(_ mark: String, at n: Int) -> Bool { n + mark.count <= c.count && String(c[n..<(n + mark.count)]) == mark }
        while i < c.count {
            if c[i] == "\\", i + 1 < c.count, c[i + 1].isPunctuation || c[i + 1].isSymbol {
                put(String(c[i + 1])); i += 2; continue
            }
            if c[i] == "`" {
                let run = c[i...].prefix { $0 == "`" }.count, mark = String(repeating: "`", count: run)
                let start = i + run
                let end = (start..<max(start, c.count)).first { has(mark, at: $0) } ?? c.count
                put(String(c[start..<end]), code: true)
                i = min(c.count, end + run)
                continue
            }
            if has("**", at: i) || has("__", at: i) && !isInsideWord(c, i, 2) {
                style.bold.toggle(); i += 2; continue
            }
            if has("~~", at: i) { style.struck.toggle(); i += 2; continue }
            if c[i] == "*" || c[i] == "_", !isInsideWord(c, i, 1) || (c[i] == "*" && style.italic) {
                // A star with room on both sides is a star: 3 * 4.
                let opens = i + 1 < c.count && !c[i + 1].isWhitespace, closes = i > 0 && !c[i - 1].isWhitespace
                if style.italic ? closes : opens { style.italic.toggle(); i += 1; continue }
                // At the very end it may yet become a mark: held back until the next piece.
                if i + 1 == c.count, !style.italic { i += 1; continue }
            }
            if c[i] == "[", let (label, address, next) = link(c, i) {
                put(label, link: address); i = next; continue
            }
            if c[i] == "h", i == 0 || !c[i - 1].isLetter, has("https://", at: i) || has("http://", at: i) {
                var end = i
                while end < c.count, !c[end].isWhitespace, !"<>\"`*|".contains(c[end]) { end += 1 }
                while end > i, ".,;:!?)".contains(c[end - 1]) { end -= 1 }
                let address = String(c[i..<end])
                put(address, link: webAddress(address)); i = end; continue
            }
            put(String(c[i])); i += 1
        }
        return out
    }

    private static func isInsideWord(_ c: [Character], _ i: Int, _ length: Int) -> Bool {
        let after = i + length
        return i > 0 && after < c.count && (c[i - 1].isLetter || c[i - 1].isNumber) && (c[after].isLetter || c[after].isNumber)
    }

    /// `[label](address)`. One whose address is still being written shows its label; without one, brackets are brackets.
    private static func link(_ c: [Character], _ i: Int) -> (String, String?, Int)? {
        guard let close = c[i...].firstIndex(of: "]"), close > i + 1, close + 1 < c.count, c[close + 1] == "(" else { return nil }
        let label = String(c[(i + 1)..<close])
        guard let end = c[(close + 2)...].firstIndex(of: ")") else {
            let rest = c[(close + 2)...]
            return rest.contains(where: \.isWhitespace) ? nil : (label, nil, c.count)
        }
        let address = String(c[(close + 2)..<end]).split(separator: " ").first.map(String.init) ?? ""
        return (label, webAddress(address), end + 1)
    }

    /// Whether a click on a link in an answer opens it.
    public static func opens(_ address: String) -> Bool { webAddress(address) != nil }

    /// Only web pages: an answer written from a page's text must not open a file or another app.
    static func webAddress(_ text: String) -> String? {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host?.isEmpty == false else { return nil }
        return text
    }
}
