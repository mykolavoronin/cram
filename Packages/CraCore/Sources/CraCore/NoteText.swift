import Foundation

/// How a note's Markdown reads and changes while it is written. The editor shows `•`, `○` and `●` where the file has
/// `- `, `- [ ] ` and `- [x] `, so a list looks like one; the other marks stay as typed. Ranges are UTF-16, as
/// AppKit's text has them.
public enum NoteText {
    public static let bullet = "•", open = "○", done = "●"

    /// One change to the text: what goes where, and what is selected after it.
    public struct Edit: Equatable, Sendable {
        public var range: NSRange
        public var text: String
        public var selection: NSRange

        public init(range: NSRange, text: String, selection: NSRange) {
            (self.range, self.text, self.selection) = (range, text, selection)
        }
    }

    // MARK: The file and the page

    public static func display(fromMarkdown markdown: String) -> String {
        mapLines(markdown.replacingOccurrences(of: "\r\n", with: "\n")) { indent, rest in
            for (mark, shown) in [("- [ ]", open), ("- [x]", done), ("- [X]", done)] {
                if rest == mark { return "\(indent)\(shown) " }
                if rest.hasPrefix(mark + " ") { return "\(indent)\(shown)\(rest.dropFirst(mark.count))" }
            }
            for mark in ["- ", "* ", "+ "] where rest.hasPrefix(mark) { return "\(indent)\(bullet)\(rest.dropFirst(1))" }
            return "\(indent)\(rest)"
        }
    }

    public static func markdown(fromDisplay text: String) -> String {
        mapLines(text) { indent, rest in
            for (shown, mark) in [(open, "- [ ]"), (done, "- [x]"), (bullet, "-")] where rest.hasPrefix(shown + " ") {
                return "\(indent)\(mark)\(rest.dropFirst(shown.count))"
            }
            return "\(indent)\(rest)"
        }
    }

    /// Each line outside a ``` block through `change`, its indent apart.
    private static func mapLines(_ text: String, _ change: (String, String) -> String) -> String {
        var fenced = false
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let indent = String(line.prefix { $0 == " " || $0 == "\t" })
            let rest = String(line.dropFirst(indent.count))
            if rest.hasPrefix("```") {
                fenced.toggle()
                return String(line)
            }
            return fenced ? String(line) : change(indent, rest)
        }.joined(separator: "\n")
    }

    // MARK: A line's mark

    public enum Kind: Equatable, Sendable {
        case bullet, check(done: Bool), number(Int), quote, heading(Int)
    }

    /// The mark a line starts with, as shown.
    public struct Marker: Equatable, Sendable {
        public var kind: Kind
        public var indent: String
        /// The mark after the indent, its space included.
        public var mark: String
        public var length: Int { indent.utf16.count + mark.utf16.count }

        /// The mark the next line gets; nil after a heading, which stands alone.
        var next: String? {
            switch kind {
            case .bullet: NoteText.bullet + " "
            case .check: NoteText.open + " "
            case .number(let n): "\(n + 1). "
            case .quote: "> "
            case .heading: nil
            }
        }
    }

    public static func lineMarker(of line: String) -> Marker? {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        let rest = line.dropFirst(indent.count)
        func made(_ kind: Kind, _ mark: String) -> Marker { Marker(kind: kind, indent: indent, mark: mark) }
        if rest.hasPrefix(bullet + " ") { return made(.bullet, bullet + " ") }
        if rest.hasPrefix(open + " ") { return made(.check(done: false), open + " ") }
        if rest.hasPrefix(done + " ") { return made(.check(done: true), done + " ") }
        if rest.hasPrefix("> ") { return made(.quote, "> ") }
        let hashes = rest.prefix { $0 == "#" }
        if (1...3).contains(hashes.count), rest.dropFirst(hashes.count).hasPrefix(" ") {
            return made(.heading(hashes.count), "\(hashes) ")
        }
        let digits = rest.prefix { ("0"..."9").contains($0) }
        if (1...4).contains(digits.count), rest.dropFirst(digits.count).hasPrefix(". "), let n = Int(digits) {
            return made(.number(n), "\(digits). ")
        }
        return nil
    }

    /// The line at `location`, without its line break.
    static func lineRange(at location: Int, in text: NSString) -> NSRange {
        var start = 0, contentsEnd = 0
        text.getLineStart(&start, end: nil, contentsEnd: &contentsEnd,
                          for: NSRange(location: min(max(0, location), text.length), length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }

    // MARK: Typing

    /// Return in a list: the next line gets the list's mark, and Return on an empty item ends the list. nil leaves
    /// Return to the text view.
    public static func returnKey(in text: String, selection: NSRange) -> Edit? {
        let all = text as NSString
        guard selection.length == 0, selection.location <= all.length else { return nil }
        let line = lineRange(at: selection.location, in: all)
        let content = all.substring(with: line)
        guard let marker = lineMarker(of: content), let next = marker.next,
              selection.location >= line.location + marker.length else { return nil }
        if (content as NSString).substring(from: marker.length).trimmingCharacters(in: .whitespaces).isEmpty {
            return Edit(range: line, text: "", selection: NSRange(location: line.location, length: 0))
        }
        let added = "\n" + marker.indent + next
        return Edit(range: selection, text: added,
                    selection: NSRange(location: selection.location + added.utf16.count, length: 0))
    }

    /// A space after `-`, `*`, `+`, `[]` or `[ ]` at a line's start makes the list item or the checkbox. nil types the
    /// space.
    public static func space(in text: String, selection: NSRange) -> Edit? {
        let all = text as NSString
        guard selection.length == 0, selection.location <= all.length else { return nil }
        let line = lineRange(at: selection.location, in: all)
        let before = all.substring(with: NSRange(location: line.location, length: selection.location - line.location))
        let indent = String(before.prefix { $0 == " " || $0 == "\t" })
        let mark: String
        switch String(before.dropFirst(indent.count)) {
        case "-", "*", "+": mark = bullet + " "
        case "[]", "[ ]", bullet + " []", bullet + " [ ]": mark = open + " "
        default: return nil
        }
        let start = line.location + indent.utf16.count
        return Edit(range: NSRange(location: start, length: selection.location - start), text: mark,
                    selection: NSRange(location: start + mark.utf16.count, length: 0))
    }

    /// Tab and ⇧Tab on a list item: one step in or out. nil on any other line.
    public static func indent(in text: String, selection: NSRange, out: Bool) -> Edit? {
        let all = text as NSString
        guard selection.location <= all.length else { return nil }
        let line = lineRange(at: selection.location, in: all)
        guard let marker = lineMarker(of: all.substring(with: line)) else { return nil }
        if case .heading = marker.kind { return nil }
        let start = NSRange(location: line.location, length: 0)
        if !out {
            return Edit(range: start, text: "\t", selection: NSRange(location: selection.location + 1, length: selection.length))
        }
        guard !marker.indent.isEmpty else { return nil }
        let steps = marker.indent.hasPrefix("\t") ? 1 : min(2, marker.indent.prefix { $0 == " " }.count)
        return Edit(range: NSRange(location: line.location, length: steps), text: "",
                    selection: NSRange(location: max(line.location, selection.location - steps), length: selection.length))
    }

    // MARK: Buttons and clicks

    /// A click on the checkbox of the line at `location`; nil when the line has none. The selection stays.
    public static func toggleCheck(in text: String, at location: Int, selection: NSRange) -> Edit? {
        let all = text as NSString
        let line = lineRange(at: location, in: all)
        guard let marker = lineMarker(of: all.substring(with: line)), case .check(let isDone) = marker.kind else { return nil }
        let box = NSRange(location: line.location + marker.indent.utf16.count, length: open.utf16.count)
        return Edit(range: box, text: isDone ? open : done, selection: selection)
    }

    /// The selected lines given `kind`'s mark, or none: with every line that has text of that kind already, the mark
    /// goes, so the button that made a list ends it. Numbers count up.
    public static func setKind(_ kind: Kind?, in text: String, selection: NSRange) -> Edit {
        let all = text as NSString
        let first = lineRange(at: selection.location, in: all), last = lineRange(at: NSMaxRange(selection), in: all)
        let range = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        let lines = all.substring(with: range).components(separatedBy: "\n")
        let single = lines.count == 1
        let counted = lines.filter { single || !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let off = kind == nil || counted.allSatisfy { line in lineMarker(of: line).map { same($0.kind, kind) } ?? false }
        var number = 0
        let changed = lines.map { line -> String in
            guard single || !line.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
            let old = lineMarker(of: line)
            let indent = old?.indent ?? String(line.prefix { $0 == " " || $0 == "\t" })
            let body = (line as NSString).substring(from: old?.length ?? indent.utf16.count)
            guard !off, let kind else { return indent + body }
            number += 1
            return indent + mark(kind, number: number) + body
        }.joined(separator: "\n")
        let length = changed.utf16.count
        // A caret keeps its place from the line's end; a selection covers the changed lines.
        let after = selection.length == 0
            ? NSRange(location: range.location + max(0, length - (NSMaxRange(range) - selection.location)), length: 0)
            : NSRange(location: range.location, length: length)
        return Edit(range: range, text: changed, selection: after)
    }

    private static func same(_ a: Kind, _ b: Kind?) -> Bool {
        switch (a, b) {
        case (.check, .check?), (.number, .number?): true
        default: a == b
        }
    }

    private static func mark(_ kind: Kind, number: Int) -> String {
        switch kind {
        case .bullet: bullet + " "
        case .check(let isDone): (isDone ? done : open) + " "
        case .number: "\(number). "
        case .quote: "> "
        case .heading(let level): String(repeating: "#", count: level) + " "
        }
    }

    /// Bold (`**`), italic (`*`) or code (`` ` ``) put around the selection, or taken off when it is there already.
    public static func toggle(_ mark: String, in text: String, selection: NSRange) -> Edit {
        let all = text as NSString, n = mark.utf16.count
        let inner = all.substring(with: selection)
        if has(mark, around: selection, in: all) {
            return Edit(range: NSRange(location: selection.location - n, length: selection.length + 2 * n), text: inner,
                        selection: NSRange(location: selection.location - n, length: selection.length))
        }
        return Edit(range: selection, text: mark + inner + mark,
                    selection: NSRange(location: selection.location + n, length: selection.length))
    }

    /// Whether the characters touching `range` on both sides hold `mark`: one star is italic, two bold, three both.
    private static func has(_ mark: String, around range: NSRange, in text: NSString) -> Bool {
        let unit = (mark as NSString).character(at: 0)
        var before = 0, after = 0
        while range.location - before > 0, text.character(at: range.location - before - 1) == unit { before += 1 }
        while NSMaxRange(range) + after < text.length, text.character(at: NSMaxRange(range) + after) == unit { after += 1 }
        let run = min(before, after)
        return mark == "*" ? run == 1 || run >= 3 : run >= mark.utf16.count
    }

    // MARK: How a line looks

    public enum Look: Equatable, Sendable {
        case heading(Int), quote, finished
        case mark, bold, italic, code
        /// The stars, backquotes and hashes themselves: hidden on a line the caret isn't on.
        case syntax
    }

    public struct Span: Equatable, Sendable {
        public var range: NSRange
        public var look: Look
        public init(_ range: NSRange, _ look: Look) { (self.range, self.look) = (range, look) }
    }

    private static let code = try? NSRegularExpression(pattern: "`([^`]+)`")
    private static let bold = try? NSRegularExpression(pattern: #"\*\*(?=\S)(.+?)(?<=\S)\*\*"#)
    private static let italic = try? NSRegularExpression(pattern: #"(?<!\*)\*(?![\s*])([^*]+?)(?<![\s*])\*(?!\*)"#)

    /// How one line (without its line break) is drawn, ranges from the line's start.
    public static func spans(of line: String) -> [Span] {
        var out: [Span] = []
        let whole = NSRange(location: 0, length: line.utf16.count)
        if let marker = lineMarker(of: line) {
            let mark = NSRange(location: marker.indent.utf16.count, length: marker.mark.utf16.count)
            let rest = NSRange(location: marker.length, length: whole.length - marker.length)
            switch marker.kind {
            case .heading(let level): out += [Span(whole, .heading(level)), Span(mark, .syntax)]
            case .quote: out += [Span(whole, .quote), Span(mark, .mark)]
            case .check(let isDone) where isDone: out += [Span(mark, .mark), Span(rest, .finished)]
            case .bullet, .number, .check: out.append(Span(mark, .mark))
            }
        }
        var taken: [NSRange] = []
        func add(_ expression: NSRegularExpression?, _ look: Look, _ n: Int) {
            for match in expression?.matches(in: line, range: whole) ?? [] {
                let r = match.range
                guard !taken.contains(where: { NSIntersectionRange($0, r).length > 0 }) else { continue }
                if look == .code { taken.append(r) }
                out += [Span(match.range(at: 1), look), Span(NSRange(location: r.location, length: n), .syntax),
                        Span(NSRange(location: NSMaxRange(r) - n, length: n), .syntax)]
            }
        }
        add(code, .code, 1)
        add(bold, .bold, 2)
        add(italic, .italic, 1)
        return out
    }
}
