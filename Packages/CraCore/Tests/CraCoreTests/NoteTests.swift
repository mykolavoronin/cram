import CraCore
import Foundation
import Testing

/// Notes (after Dia's; not in Arc since 1.172): their address, file and name, and how their Markdown reads and changes
/// while it is written (NoteText).
struct NoteTests {
    let id = UUID(uuidString: "A0000000-0000-0000-0000-00000000000A")!

    @Test func theAddressAndTheFileNameTheNote() {
        #expect(Note.url(id) == "note://A0000000-0000-0000-0000-00000000000A")
        #expect(Note.id(fromURL: Note.url(id)) == id)
        #expect(Note.id(fromURL: "https://example.com/") == nil)
        #expect(Note.id(fromURL: "note://notes") == nil)
        #expect(Note.id(fromFileName: Note.fileName(id)) == id)
        #expect(Note.id(fromFileName: ".DS_Store") == nil)
        #expect(Note.id(fromFileName: "Shopping.md") == nil)
    }

    @Test func itsFirstLineWithWordsIsItsTitle() {
        #expect(Note.title(of: "") == "Untitled Note")
        #expect(Note.title(of: "\n - \n") == "Untitled Note")
        #expect(Note.title(of: "\n# Trip to **Oslo**\nBook a train") == "Trip to Oslo")
        #expect(Note.title(of: "- [ ] Milk") == "Milk")
        #expect(Note.title(of: "- [x] Eggs") == "Eggs")
        #expect(Note.title(of: String(repeating: "a", count: 200)).count == Note.titleLimit)
    }

    /// A tab showing a note has a note's glyph unless an icon was picked for it, and a group headed by it too.
    @Test func itsRowHasANotesGlyph() {
        var tab = TabData(url: Note.url(id), title: "Trip")
        #expect(GroupIcon.row(id, tab) == .note(id))
        #expect(GroupIcon.row(id, tab).commandBar.symbol == Note.symbol)
        tab.customIconKey = "picked"
        #expect(GroupIcon.row(id, tab) == .tab(id, key: tab.iconKey))
    }

    @Test func thePageKeepsAColumnWithMargins() {
        #expect(NoteLook.inset(width: 1240) == 300)
        #expect(NoteLook.inset(width: 400) == NoteLook.sideInset)
        #expect(NoteLook.heading(1) > NoteLook.heading(2))
        #expect(NoteLook.heading(9) == NoteLook.heading(3))
    }
}

struct NoteTextTests {
    typealias N = NoteText

    /// `|` in `text` is the caret, two of them a selection.
    private func at(_ text: String) -> (String, NSRange) {
        let parts = text.components(separatedBy: "|")
        let start = parts[0].utf16.count
        return (parts.joined(), NSRange(location: start, length: parts.count > 2 ? parts[1].utf16.count : 0))
    }

    /// The text after `edit`, with its caret or selection marked the same way.
    private func after(_ marked: String, _ change: (String, NSRange) -> N.Edit?) -> String? {
        let (text, selection) = at(marked)
        guard let edit = change(text, selection) else { return nil }
        let result = NSMutableString(string: text)
        result.replaceCharacters(in: edit.range, with: edit.text)
        if edit.selection.length > 0 { result.insert("|", at: NSMaxRange(edit.selection)) }
        result.insert("|", at: edit.selection.location)
        return result as String
    }

    @Test func markdownAndThePageSayTheSame() {
        let file = "Trip\n\n- [ ] Book\n- [x] Pack\n- Socks\n\t- Wool\n1. One\n> Quote\n```\n- not a list\n```\nEnd"
        let page = N.display(fromMarkdown: file)
        #expect(page == "Trip\n\n○ Book\n● Pack\n• Socks\n\t• Wool\n1. One\n> Quote\n```\n- not a list\n```\nEnd")
        #expect(N.markdown(fromDisplay: page) == file)
        #expect(N.display(fromMarkdown: "* a\r\n+ b") == "• a\n• b")
    }

    @Test func returnContinuesAListAndEndsAnEmptyOne() {
        #expect(after("• one|") { N.returnKey(in: $0, selection: $1) } == "• one\n• |")
        #expect(after("● done|") { N.returnKey(in: $0, selection: $1) } == "● done\n○ |")
        #expect(after("\t9. nine|") { N.returnKey(in: $0, selection: $1) } == "\t9. nine\n\t10. |")
        #expect(after("• one\n• |") { N.returnKey(in: $0, selection: $1) } == "• one\n|")
        #expect(after("# Title|") { N.returnKey(in: $0, selection: $1) } == nil)
        #expect(after("words|") { N.returnKey(in: $0, selection: $1) } == nil)
        // Before the item's text, Return moves the item down.
        #expect(after("|• one") { N.returnKey(in: $0, selection: $1) } == nil)
    }

    @Test func aTypedMarkBecomesAListItem() {
        #expect(after("-|") { N.space(in: $0, selection: $1) } == "• |")
        #expect(after("a\n*|") { N.space(in: $0, selection: $1) } == "a\n• |")
        #expect(after("[]|") { N.space(in: $0, selection: $1) } == "○ |")
        #expect(after("• [ ]|") { N.space(in: $0, selection: $1) } == "○ |")
        #expect(after("a -|") { N.space(in: $0, selection: $1) } == nil)
    }

    @Test func tabMovesAnItemInAndOut() {
        #expect(after("• one|") { N.indent(in: $0, selection: $1, out: false) } == "\t• one|")
        #expect(after("\t• one|") { N.indent(in: $0, selection: $1, out: true) } == "• one|")
        #expect(after("  • one|") { N.indent(in: $0, selection: $1, out: true) } == "• one|")
        #expect(after("• one|") { N.indent(in: $0, selection: $1, out: true) } == nil)
        #expect(after("words|") { N.indent(in: $0, selection: $1, out: false) } == nil)
    }

    @Test func aClickTicksABoxAndLeavesTheCaret() {
        #expect(after("○ a\n○ b|") { N.toggleCheck(in: $0, at: 0, selection: $1) } == "● a\n○ b|")
        #expect(after("● a|") { N.toggleCheck(in: $0, at: 1, selection: $1) } == "○ a|")
        #expect(after("• a|") { N.toggleCheck(in: $0, at: 0, selection: $1) } == nil)
    }

    @Test func aListButtonMakesAListAndEndsIt() {
        #expect(after("|a\n\nb|") { N.setKind(.check(done: false), in: $0, selection: $1) } == "|○ a\n\n○ b|")
        #expect(after("|○ a\n● b|") { N.setKind(.check(done: false), in: $0, selection: $1) } == "|a\nb|")
        #expect(after("|a\nb|") { N.setKind(.number(1), in: $0, selection: $1) } == "|1. a\n2. b|")
        #expect(after("• a|") { N.setKind(.heading(2), in: $0, selection: $1) } == "## a|")
        #expect(after("## a|") { N.setKind(nil, in: $0, selection: $1) } == "a|")
        #expect(after("|") { N.setKind(.bullet, in: $0, selection: $1) } == "• |")
    }

    @Test func boldAndItalicGoOnAndOff() {
        #expect(after("a |b| c") { N.toggle("**", in: $0, selection: $1) } == "a **|b|** c")
        #expect(after("a **|b|** c") { N.toggle("**", in: $0, selection: $1) } == "a |b| c")
        #expect(after("**|b|**") { N.toggle("*", in: $0, selection: $1) } == "***|b|***")
        #expect(after("***|b|***") { N.toggle("*", in: $0, selection: $1) } == "**|b|**")
    }

    @Test func aLinesLooks() {
        #expect(N.spans(of: "plain").isEmpty)
        #expect(N.spans(of: "## Head") == [.init(NSRange(location: 0, length: 7), .heading(2)), .init(NSRange(location: 0, length: 3), .syntax)])
        #expect(N.spans(of: "● did") == [.init(NSRange(location: 0, length: 2), .mark), .init(NSRange(location: 2, length: 3), .finished)])
        #expect(N.spans(of: "○ do") == [.init(NSRange(location: 0, length: 2), .mark)])
        #expect(N.spans(of: "a **b**").contains(.init(NSRange(location: 4, length: 1), .bold)))
        #expect(N.spans(of: "a *b*").contains(.init(NSRange(location: 3, length: 1), .italic)))
        // Stars in code stay stars.
        #expect(N.spans(of: "`**b**`").allSatisfy { $0.look != .bold })
        #expect(N.spans(of: "2 * 3 * 4").isEmpty)
    }
}
