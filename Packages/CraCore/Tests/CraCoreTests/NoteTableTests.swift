@testable import CraCore
import Foundation
import Testing

/// Tables in notes: Markdown rows the caret walks through cell by cell. `^` marks the caret.
struct NoteTableTests {
    private let trip = "| City | Days |\n| --- | --- |\n| Lisbon | 3 |\n|  |  |"

    private func table(_ text: String, at location: Int = 0) throws -> NoteTable { try #require(NoteTable(at: location, in: text)) }
    private func place(_ needle: String, in text: String) -> Int { (text as NSString).range(of: needle).location }

    private func after(_ edit: NoteText.Edit?, _ text: String) throws -> (text: String, caret: Int) {
        let edit = try #require(edit)
        return ((text as NSString).replacingCharacters(in: edit.range, with: edit.text), edit.selection.location)
    }

    private func edit(_ move: NoteTable.Move?) -> NoteText.Edit? {
        if case .edit(let edit)? = move { edit } else { nil }
    }

    @Test func itReadsRowsAndCells() throws {
        let t = try table("Before\n" + trip + "\nAfter", at: 30)
        #expect(t.rows.count == 4 && t.columns == 2)
        #expect(t.rows.map(\.isRule) == [false, true, false, false])
        #expect(t.range == NSRange(location: 7, length: trip.utf16.count))
        let all = "Before\n" + trip as NSString
        #expect(t.rows[2].cells.map { all.substring(with: $0) } == ["Lisbon", "3"])
        #expect(t.rows[3].cells.map(\.length) == [0, 0])
    }

    @Test(arguments: ["| a | b |", "a | b\n--- | ---", "| a |\n| b |", "", "|", "text"])
    func otherTextIsNoTable(text: String) { #expect(NoteTable(at: 0, in: text) == nil) }

    @Test func aBarInACellIsText() throws {
        let t = try table(#"| a \| b | c |"# + "\n| --- | --- |")
        #expect(t.columns == 2)
    }

    @Test func aDashFurtherDownIsNoRule() throws {
        #expect(try table("| a |\n| --- |\n| - |").rows.map(\.isRule) == [false, true, false])
    }

    @Test func theCaretStaysInTheCells() throws {
        let t = try table(trip)
        // Before the first bar, and on the rule from above and from below.
        #expect(t.caret(at: 0, from: 40) == 2)
        #expect(t.caret(at: t.rows[1].range.location + 3, from: 3) == t.rows[2].cells[0].location)
        #expect(t.caret(at: t.rows[1].range.location + 3, from: 60) == t.rows[0].cells[0].location)
        // → and ← step over a bar.
        let city = t.rows[0].cells[0], days = t.rows[0].cells[1]
        #expect(t.caret(at: NSMaxRange(city) + 1, from: NSMaxRange(city)) == days.location)
        #expect(t.caret(at: days.location - 1, from: days.location) == NSMaxRange(city))
        #expect(t.caret(at: city.location + 1, from: city.location) == city.location + 1)
    }

    @Test func tabGoesFromCellToCellAndAddsARow() throws {
        let t = try table(trip)
        #expect(t.tab(from: t.rows[0].cells[0].location, back: false) == .select(t.rows[0].cells[1]))
        #expect(t.tab(from: t.rows[0].cells[1].location, back: false) == .select(t.rows[2].cells[0]))
        #expect(t.tab(from: t.rows[2].cells[0].location, back: true) == .select(t.rows[0].cells[1]))
        #expect(t.tab(from: t.rows[0].cells[0].location, back: true) == .select(t.rows[0].cells[0]))
        let new = try after(edit(t.tab(from: t.rows[3].cells[1].location, back: false)), trip)
        #expect(new.text == trip + "\n|  |  |")
        #expect(new.caret == trip.utf16.count + 3)
    }

    @Test func returnGoesDownAndLeavesFromAnEmptyRow() throws {
        let t = try table(trip)
        #expect(t.returnKey(at: t.rows[0].cells[1].location) == .select(NSRange(location: NSMaxRange(t.rows[2].cells[1]), length: 0)))
        let left = try after(edit(t.returnKey(at: t.rows[3].cells[0].location)), trip)
        #expect(left.text == "| City | Days |\n| --- | --- |\n| Lisbon | 3 |\n")
        #expect(left.caret == left.text.utf16.count)
        let full = "| a | b |\n| --- | --- |\n| c | d |"
        let grown = try table(full)
        let more = try after(edit(grown.returnKey(at: grown.rows[2].cells[1].location)), full)
        #expect(more.text == full + "\n|  |  |" && more.caret == full.utf16.count + 6)
        #expect(try table(more.text, at: more.caret).rows[3].cells[1].location == more.caret)
    }

    @Test func aNewTableStandsOnItsOwnLines() throws {
        let empty = try after(NoteTable.insert(in: "", selection: NSRange(location: 0, length: 0)), "")
        let t = try table(empty.text)
        #expect(t.rows.count == 4 && t.columns == 3 && empty.text.hasSuffix("|\n"))
        #expect(empty.caret == t.rows[0].cells[0].location)
        let under = try after(NoteTable.insert(in: "Trip\nMore", selection: NSRange(location: 2, length: 0)), "Trip\nMore")
        #expect(under.text.hasPrefix("Trip\n|") && under.text.hasSuffix("|\nMore"))
        #expect(try table(under.text, at: under.caret).rows[0].cells[0].location == under.caret)
    }

    @Test func columnsAndRowsComeAndGo() throws {
        let t = try table(trip), lisbon = place("Lisbon", in: trip)
        let wide = try after(t.addColumn(at: lisbon, in: trip), trip)
        #expect(wide.text == "| City |  | Days |\n| --- | --- | --- |\n| Lisbon |  | 3 |\n|  |  |  |")
        #expect(try table(wide.text, at: wide.caret).rows[2].cells[1].location == wide.caret)
        #expect(try after(t.deleteColumn(at: lisbon, in: trip), trip).text == "| Days |\n| --- |\n| 3 |\n|  |")
        let short = try after(t.deleteRow(at: lisbon), trip)
        #expect(short.text == "| City | Days |\n| --- | --- |\n|  |  |")
        #expect(short.caret == NSMaxRange(t.rows[0].cells[0]))
        #expect(t.deleteRow(at: 2) == nil)
        let one = "| a |\n| --- |"
        #expect(try after(table(one).deleteColumn(at: 2, in: one), one).text.isEmpty)
    }

    @Test func backspaceKeepsTheBars() throws {
        let t = try table(trip), lisbon = place("Lisbon", in: trip)
        #expect(t.holdsBackspace(at: lisbon) && !t.holdsBackspace(at: lisbon + 1))
    }

    @Test func aNoteThatStartsWithATableIsNamedByItsWords() {
        #expect(Note.title(of: "| City | Days |\n| --- | --- |") == "City Days")
        #expect(Note.title(of: "|  |  |\n| --- | --- |\n|  |  |\nTrip") == "Trip")
    }

    @Test func aColumnIsAsWideAsItsWidestCell() {
        #expect(NoteTable.columnWidths([[10, 200], [90, 20], [5]]) == [90, 200])
        #expect(NoteTable.columnWidths([[10]]) == [NoteTable.narrowest])
        #expect(NoteTable.columnWidths([]).isEmpty)
    }
}
