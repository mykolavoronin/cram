import Foundation

/// A table in a note, after Dia's: Markdown's own rows of `| a | b |` with a rule of dashes under the first. The text
/// stays as it is in the file; the editor draws the grid and widens the columns. Ranges are UTF-16.
public struct NoteTable: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        /// The line, without its line break.
        public var range: NSRange
        /// Where its bars are.
        public var bars: [Int]
        /// What each cell holds, the space inside each bar left out: where the caret can stand.
        public var cells: [NSRange]
        /// The line of dashes, which is not drawn.
        public var isRule: Bool
    }

    public var rows: [Row]
    public var range: NSRange {
        guard let first = rows.first?.range, let last = rows.last?.range else { return NSRange(location: 0, length: 0) }
        return NSRange(location: first.location, length: NSMaxRange(last) - first.location)
    }
    public var columns: Int { rows.first?.cells.count ?? 0 }

    /// What a key does in a table: an edit, or only the caret or selection moved.
    public enum Move: Equatable, Sendable { case edit(NoteText.Edit), select(NSRange) }

    // MARK: Reading

    /// The bars of a line that is a table's row, from its start; nil for any other line. `\|` is text.
    static func bars(of line: String) -> [Int]? {
        let units = Array(line.utf16), bar = UInt16(124), slash = UInt16(92), space = UInt16(32)
        var out: [Int] = [], escaped = false
        for (n, unit) in units.enumerated() {
            if unit == bar, !escaped { out.append(n) }
            escaped = unit == slash && !escaped
        }
        guard out.count >= 2, out.first == 0, let last = out.last, units[(last + 1)...].allSatisfy({ $0 == space }) else { return nil }
        return out
    }

    static func isRule(_ line: String) -> Bool {
        guard bars(of: line) != nil else { return false }
        return line.split(separator: "|", omittingEmptySubsequences: true).filter { !$0.allSatisfy(\.isWhitespace) }
            .allSatisfy { part in
                let dashes = part.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: ":"))
                return !dashes.isEmpty && dashes.allSatisfy { $0 == "-" }
            } && line.contains("-")
    }

    /// The table the line at `location` is a row of.
    public init?(at location: Int, in text: String) {
        let all = text as NSString
        guard location <= all.length else { return nil }
        func row(_ at: Int) -> Row? {
            let line = NoteText.lineRange(at: at, in: all), content = all.substring(with: line)
            guard let bars = Self.bars(of: content) else { return nil }
            let places = bars.map { $0 + line.location }
            let cells = zip(places, places.dropFirst()).map { left, right -> NSRange in
                var start = left + 1, end = right
                if start < end, all.character(at: start) == 32 { start += 1 }
                if start < end, all.character(at: end - 1) == 32 { end -= 1 }
                return NSRange(location: start, length: end - start)
            }
            return Row(range: line, bars: places, cells: cells, isRule: Self.isRule(content))
        }
        guard let here = row(location) else { return nil }
        var found = [here]
        while let first = found.first, first.range.location > 0, let above = row(first.range.location - 1) { found.insert(above, at: 0) }
        while let last = found.last, NSMaxRange(last.range) < all.length, let below = row(NSMaxRange(last.range) + 1) { found.append(below) }
        guard found.count >= 2, found[1].isRule else { return nil }
        // Only the second line is the rule: a cell further down can hold a dash.
        rows = found.enumerated().map { n, row in
            var row = row
            row.isRule = n == 1
            return row
        }
    }

    /// The row and column the caret is in; the rule counts as the first row.
    private func place(of location: Int) -> (row: Int, column: Int)? {
        guard let row = rows.firstIndex(where: { location >= $0.range.location && location <= NSMaxRange($0.range) }) else { return nil }
        let column = rows[row].bars.dropFirst().firstIndex { location <= $0 }.map { $0 - 1 } ?? rows[row].cells.count - 1
        return (rows[row].isRule ? 0 : row, max(0, min(column, rows[row].cells.count - 1)))
    }

    /// Where a caret set at `location` goes: into a cell's text, off its bars and off the rule. `from` says which way it was going.
    public func caret(at location: Int, from: Int) -> Int {
        guard let row = rows.first(where: { location >= $0.range.location && location <= NSMaxRange($0.range) }) else { return location }
        if row.isRule {
            let target = from <= location && rows.count > 2 ? rows[2] : rows[0]
            let column = max(0, min((row.bars.dropFirst().firstIndex { location <= $0 } ?? 1) - 1, target.cells.count - 1))
            return target.cells[column].location
        }
        let near = row.cells.min { distance(location, $0) < distance(location, $1) } ?? row.range
        // Right from a cell's end is the next cell, and left from its start the one before.
        if abs(location - from) == 1, let now = row.cells.firstIndex(where: { distance(from, $0) == 0 }), distance(location, row.cells[now]) > 0 {
            if location > from, now + 1 < row.cells.count { return row.cells[now + 1].location }
            if location < from, now > 0 { return NSMaxRange(row.cells[now - 1]) }
        }
        return min(max(location, near.location), NSMaxRange(near))
    }

    private func distance(_ location: Int, _ cell: NSRange) -> Int {
        location < cell.location ? cell.location - location : max(0, location - NSMaxRange(cell))
    }

    // MARK: Keys

    /// Tab: the next cell, its text selected, and a new row after the last one. ⇧Tab: the cell before.
    public func tab(from location: Int, back: Bool) -> Move? {
        guard let now = place(of: location) else { return nil }
        let cells = rows.enumerated().filter { !$1.isRule }.flatMap { n, row in row.cells.indices.map { (row: n, column: $0) } }
        guard let index = cells.firstIndex(where: { $0 == now }) else { return nil }
        let next = index + (back ? -1 : 1)
        if next < 0 { return .select(rows[now.row].cells[now.column]) }
        if next == cells.count { return .edit(newRow(after: rows.count - 1, column: 0)) }
        return .select(rows[cells[next].row].cells[cells[next].column])
    }

    /// Return: the cell below, a new row after the last one, and out of the table from a last row left empty.
    public func returnKey(at location: Int) -> Move? {
        guard let now = place(of: location) else { return nil }
        if let below = rows.indices.first(where: { $0 > now.row && !rows[$0].isRule }) {
            let cell = rows[below].cells[min(now.column, rows[below].cells.count - 1)]
            return .select(NSRange(location: NSMaxRange(cell), length: 0))
        }
        let row = rows[now.row]
        if now.row > 2, row.cells.allSatisfy({ $0.length == 0 }) {
            let end = NSMaxRange(rows[now.row - 1].range)
            return .edit(.init(range: NSRange(location: end, length: NSMaxRange(row.range) - end), text: "\n",
                               selection: NSRange(location: end + 1, length: 0)))
        }
        return .edit(newRow(after: rows.count - 1, column: now.column))
    }

    /// Whether ⌫ at `location` would take a bar away: at the start of a cell.
    public func holdsBackspace(at location: Int) -> Bool { rows.contains { $0.cells.contains { $0.location == location } } }

    private func newRow(after row: Int, column: Int) -> NoteText.Edit {
        let end = NSMaxRange(rows[row].range)
        return .init(range: NSRange(location: end, length: 0), text: "\n" + Self.emptyRow(columns),
                     selection: NSRange(location: end + 1 + Self.emptyCell * column + 2, length: 0))
    }

    /// The characters of an empty cell with its left bar: `|  `.
    private static let emptyCell = 3
    private static func emptyRow(_ columns: Int) -> String { String(repeating: "|  ", count: columns) + "|" }

    // MARK: Menu

    /// A table of three columns and three rows on the caret's line, or under it when it has text; the caret in its first cell.
    public static func insert(in text: String, selection: NSRange) -> NoteText.Edit {
        let all = text as NSString
        let line = NoteText.lineRange(at: selection.location, in: all)
        let empty = all.substring(with: line).allSatisfy(\.isWhitespace)
        let rule = String(repeating: "| --- ", count: 3) + "|"
        let table = [emptyRow(3), rule, emptyRow(3), emptyRow(3)].joined(separator: "\n")
        // A line under it, so writing can go on there.
        let after = NSMaxRange(line) == all.length ? "\n" : ""
        let lead = empty ? "" : "\n"
        let start = empty ? line.location : NSMaxRange(line)
        return .init(range: NSRange(location: start, length: empty ? line.length : 0), text: lead + table + after,
                     selection: NSRange(location: start + lead.utf16.count + 2, length: 0))
    }

    /// A column after the caret's.
    public func addColumn(at location: Int, in text: String) -> NoteText.Edit? {
        guard let now = place(of: location) else { return nil }
        let before = rows[now.row].bars[now.column + 1] + 1
        // The rows above the caret's grow too.
        let above = rows[..<now.row].reduce(0) { $0 + (now.column + 1 < $1.bars.count ? ($1.isRule ? 6 : 3) : 0) }
        return rebuilt(text, selection: before + above + 1) { row, line in
            guard now.column + 1 < row.bars.count else { return line }
            let at = row.bars[now.column + 1] - row.range.location + 1
            return line.replacingCharacters(in: NSRange(location: at, length: 0), with: row.isRule ? " --- |" : "  |") as NSString
        }
    }

    /// The caret's column gone; with it the table, when it was the only one.
    public func deleteColumn(at location: Int, in text: String) -> NoteText.Edit? {
        guard let now = place(of: location) else { return nil }
        guard columns > 1 else { return .init(range: range, text: "", selection: NSRange(location: range.location, length: 0)) }
        return rebuilt(text, selection: range.location + 2) { row, line in
            guard now.column + 1 < row.bars.count, row.cells.count > 1 else { return line }
            let left = row.bars[now.column] - row.range.location, right = row.bars[now.column + 1] - row.range.location
            return line.replacingCharacters(in: NSRange(location: left, length: right - left), with: "") as NSString
        }
    }

    /// The caret's row gone. The first row stays: it is the table's heading.
    public func deleteRow(at location: Int) -> NoteText.Edit? {
        guard let now = place(of: location), now.row > 1 else { return nil }
        let end = NSMaxRange(rows[now.row - 1].range)
        let up = rows[now.row > 2 ? now.row - 1 : 0].cells[0]
        return .init(range: NSRange(location: end, length: NSMaxRange(rows[now.row].range) - end), text: "",
                     selection: NSRange(location: NSMaxRange(up), length: 0))
    }

    private func rebuilt(_ text: String, selection: Int, _ change: (Row, NSString) -> NSString) -> NoteText.Edit {
        let all = text as NSString
        let lines = rows.map { change($0, all.substring(with: $0.range) as NSString) as String }
        return .init(range: range, text: lines.joined(separator: "\n"), selection: NSRange(location: selection, length: 0))
    }

    // MARK: Widths

    /// The narrowest a column gets, and the room on either side of a cell's text.
    public static let narrowest = 72.0, padding = 9.0, rowHeight = 32.0

    /// Each column as wide as its widest cell; `widths` are the cells' own, row by row.
    public static func columnWidths(_ widths: [[Double]]) -> [Double] {
        (0..<(widths.map(\.count).max() ?? 0)).map { n in max(narrowest, widths.compactMap { n < $0.count ? $0[n] : nil }.max() ?? 0) }
    }
}
