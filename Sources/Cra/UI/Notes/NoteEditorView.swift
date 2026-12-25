import AppKit
import SwiftUI

/// A note's page: its text on dotted paper, drawn from Markdown as it is written (CraCore NoteText), with Text Style,
/// Checklist and Copy at the top right. Not in Arc; after Dia's notes, with Cra's own parts.
@MainActor
final class NoteEditorView: NSView, NSTextViewDelegate {
    let id: UUID
    private(set) var title: String
    var onTitle: (String) -> Void = { _ in }
    var onAppearanceChange: () -> Void = {}

    private let scroll = NSScrollView()
    let text: NoteTextView
    private let bar = NoteBar()
    /// The note's own, so ⌘Z here takes back typing and nothing else in the window.
    private let undo = UndoManager()
    private var saving: DispatchWorkItem?
    /// Changed since it was last written.
    private var dirty = false

    init(id: UUID) {
        self.id = id
        let markdown = NoteFiles.load(id)
        title = Note.title(of: markdown)
        // TextKit 1: the checkboxes are drawn where its layout manager puts their characters.
        let storage = NSTextStorage(string: NoteText.display(fromMarkdown: markdown))
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        text = NoteTextView(frame: .zero, textContainer: container)
        super.init(frame: .zero)
        wantsLayer = true
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.minSize = .zero
        text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        text.isRichText = false
        text.importsGraphics = false
        text.allowsUndo = true
        text.isAutomaticLinkDetectionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.drawsBackground = false
        text.delegate = self
        text.setAccessibilityLabel(L10n.tr("Note"))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = text
        addSubview(scroll)
        bar.onStyle = { [weak self] in self?.showStyles() }
        bar.onChecklist = { [weak self] in self?.setKind(.check(done: false)) }
        bar.onCopy = { [weak self] in self?.copyNote() }
        addSubview(bar)
        applyColors()
        text.styleAll()
        NoteFiles.opened(self)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        let inset = NSSize(width: NoteLook.inset(width: bounds.width), height: NoteLook.topInset)
        if text.textContainerInset != inset { text.textContainerInset = inset }
        // The whole page takes a click, and dots, below a short note.
        text.minSize = NSSize(width: 0, height: bounds.height)
        if text.frame.width != bounds.width || text.frame.height < bounds.height {
            text.setFrameSize(NSSize(width: bounds.width, height: max(text.frame.height, bounds.height)))
        }
        bar.frame = NSRect(x: max(0, bounds.width - NoteBar.size.width - 12), y: 10, width: NoteBar.size.width, height: NoteBar.size.height)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
        text.styleAll()
        onAppearanceChange()
    }

    static var dark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    static var paper: String { NoteLook.paper(dark: dark) }

    private func applyColors() {
        layer?.backgroundColor = NSColor(hex: Self.paper).cgColor
        bar.applyColors()
    }

    func focus() { window?.makeFirstResponder(text) }

    var zoom: Double {
        get { text.zoom }
        set { text.zoom = newValue }
    }

    // MARK: Text

    var markdown: String { NoteText.markdown(fromDisplay: text.string) }

    func textDidChange(_ notification: Notification) {
        text.styleEdited()
        dirty = true
        let new = Note.title(of: markdown)
        if new != title {
            title = new
            onTitle(new)
        }
        saving?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NoteLook.saveDelay, execute: work)
    }

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    /// In a table the caret stands in the cells, never on a bar or the rule (NoteTable).
    func textView(_ view: NSTextView, willChangeSelectionFromCharacterRange old: NSRange, toCharacterRange new: NSRange) -> NSRange {
        guard new.length == 0, let table = NoteTable(at: new.location, in: view.string) else { return new }
        return NSRange(location: table.caret(at: new.location, from: old.location), length: 0)
    }

    func textViewDidChangeSelection(_ notification: Notification) { text.caretMoved() }

    func saveNow() {
        saving?.cancel()
        saving = nil
        guard dirty else { return }
        dirty = !NoteFiles.save(markdown, of: id, from: self)
    }

    /// The same note edited in another tab: this one follows, its caret where it was.
    func replace(with markdown: String) {
        let caret = text.selectedRange()
        text.string = NoteText.display(fromMarkdown: markdown)
        undo.removeAllActions()
        text.styleAll()
        let length = (text.string as NSString).length
        text.setSelectedRange(NSRange(location: min(caret.location, length), length: 0))
        dirty = false
        title = Note.title(of: markdown)
        onTitle(title)
    }

    // MARK: The bar

    func setKind(_ kind: NoteText.Kind?) {
        focus()
        text.apply(NoteText.setKind(kind, in: text.string, selection: text.selectedRange()))
    }

    private func toggle(_ mark: String) {
        focus()
        text.apply(NoteText.toggle(mark, in: text.string, selection: text.selectedRange()))
    }

    private func copyNote() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
    }

    private func showStyles() {
        let menu = NSMenu()
        MenuItems.add(menu, L10n.tr("Heading")) { [weak self] in self?.setKind(.heading(1)) }
        MenuItems.add(menu, L10n.tr("Subheading")) { [weak self] in self?.setKind(.heading(2)) }
        MenuItems.add(menu, L10n.tr("Plain Text")) { [weak self] in self?.setKind(nil) }
        menu.addItem(.separator())
        MenuItems.add(menu, L10n.tr("Bulleted List")) { [weak self] in self?.setKind(.bullet) }
        MenuItems.add(menu, L10n.tr("Numbered List")) { [weak self] in self?.setKind(.number(1)) }
        MenuItems.add(menu, L10n.tr("Quote")) { [weak self] in self?.setKind(.quote) }
        menu.addItem(.separator())
        addTableItems(to: menu)
        menu.addItem(.separator())
        MenuItems.add(menu, L10n.tr("Bold")) { [weak self] in self?.toggle("**") }
        MenuItems.add(menu, L10n.tr("Italic")) { [weak self] in self?.toggle("*") }
        MenuItems.add(menu, L10n.tr("Code")) { [weak self] in self?.toggle("`") }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bar.bounds.maxY + 4), in: bar)
    }

    /// A new table, or in one what changes it.
    private func addTableItems(to menu: NSMenu) {
        let at = text.selectedRange().location
        guard let table = NoteTable(at: at, in: text.string) else {
            MenuItems.add(menu, L10n.tr("Table")) { [weak self] in self?.insertTable() }
            return
        }
        func add(_ title: String, _ edit: NoteText.Edit?) {
            guard let edit else { return }
            MenuItems.add(menu, title) { [weak self] in
                self?.focus()
                self?.text.apply(edit)
            }
        }
        add(L10n.tr("Add Column"), table.addColumn(at: at, in: text.string))
        add(L10n.tr("Delete Column"), table.deleteColumn(at: at, in: text.string))
        add(L10n.tr("Delete Row"), table.deleteRow(at: at))
    }

    private func insertTable() {
        focus()
        text.apply(NoteTable.insert(in: text.string, selection: text.selectedRange()))
    }

    /// Scenarios: `type:<text>` at the caret as keys do (`\n` is Return, `\t` Tab), `table`, `check`, `click` on the first checkbox; then what the page holds.
    func debug(_ step: String) -> String {
        if step.hasPrefix("type:") {
            focus()
            for c in step.dropFirst(5).replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\t", with: "\t") {
                if c == "\n" { text.insertNewline(nil) } else if c == "\t" { text.insertTab(nil) } else { text.insertText(String(c), replacementRange: text.selectedRange()) }
            }
        } else if step == "table" {
            insertTable()
        } else if step == "check" {
            setKind(.check(done: false))
        } else if step == "click" {
            text.clickFirstBox()
        }
        saveNow()
        return "title=\(title) text=\(markdown.replacingOccurrences(of: "\n", with: "|"))"
    }
}

/// The note's text: Return, Space and Tab keep lists going, a click on a checkbox ticks it, and copying gives Markdown.
@MainActor
final class NoteTextView: NSTextView {
    /// Text size steps as a page's zoom has them: 1.2 to the power of the level.
    var zoom: Double = 0 { didSet { if zoom != oldValue { styleAll() } } }
    private var scale: CGFloat { CGFloat(pow(1.2, zoom)) }
    /// The paragraph the caret is in: its stars and hashes show.
    private var active = NSRange(location: 0, length: 0)

    private var ink: NSColor { .labelColor }
    private var faint: NSColor { .tertiaryLabelColor }
    private var all: NSString { string as NSString }

    /// What the edit under way puts in the text.
    private var edited = NSRange(location: 0, length: 0)

    // MARK: Editing

    override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool {
        guard super.shouldChangeText(in: range, replacementString: replacementString) else { return false }
        edited = NSRange(location: range.location, length: replacementString?.utf16.count ?? range.length)
        return true
    }

    /// Through the text view's own editing, so ⌘Z takes it back.
    func apply(_ edit: NoteText.Edit) {
        guard shouldChangeText(in: edit.range, replacementString: edit.text) else { return }
        textStorage?.replaceCharacters(in: edit.range, with: edit.text)
        setSelectedRange(edit.selection)
        didChangeText()
    }

    /// The table the caret is in.
    private var table: NoteTable? { NoteTable(at: selectedRange().location, in: string) }

    private func perform(_ move: NoteTable.Move) {
        switch move {
        case .edit(let edit): apply(edit)
        case .select(let range): setSelectedRange(range)
        }
        scrollRangeToVisible(selectedRange())
    }

    override func deleteBackward(_ sender: Any?) {
        // At a cell's start there is only a bar to take away.
        if selectedRange().length == 0, table?.holdsBackspace(at: selectedRange().location) == true { return }
        super.deleteBackward(sender)
    }

    override func insertNewline(_ sender: Any?) {
        if let move = table?.returnKey(at: selectedRange().location) { return perform(move) }
        if let edit = NoteText.returnKey(in: string, selection: selectedRange()) { apply(edit) } else { super.insertNewline(sender) }
    }

    override func insertText(_ insert: Any, replacementRange: NSRange) {
        if insert as? String == " ", !hasMarkedText(), let edit = NoteText.space(in: string, selection: selectedRange()) {
            apply(edit)
        } else if insert as? String == "|", table != nil {
            // A bar in a cell is text, not the cell's end.
            super.insertText("\\|", replacementRange: replacementRange)
        } else {
            super.insertText(insert, replacementRange: replacementRange)
        }
    }

    override func insertTab(_ sender: Any?) {
        if let move = table?.tab(from: selectedRange().location, back: false) { return perform(move) }
        if let edit = NoteText.indent(in: string, selection: selectedRange(), out: false) { apply(edit) } else { super.insertTab(sender) }
    }

    override func insertBacktab(_ sender: Any?) {
        if let move = table?.tab(from: selectedRange().location, back: true) { return perform(move) }
        if let edit = NoteText.indent(in: string, selection: selectedRange(), out: true) { apply(edit) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let keys = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if keys == .command, window?.firstResponder === self {
            switch event.charactersIgnoringModifiers {
            case "b": apply(NoteText.toggle("**", in: string, selection: selectedRange())); return true
            case "i": apply(NoteText.toggle("*", in: string, selection: selectedRange())); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard type == .string else { return super.writeSelection(to: pboard, type: type) }
        return pboard.setString(NoteText.markdown(fromDisplay: all.substring(with: selectedRange())), forType: .string)
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard type == .string, let pasted = pboard.string(forType: .string) else { return super.readSelection(from: pboard, type: type) }
        // Into a cell it goes as one line.
        let cell = table.map { _ in pasted.components(separatedBy: .newlines).joined(separator: " ").replacingOccurrences(of: "|", with: "\\|") }
        super.insertText(cell ?? NoteText.display(fromMarkdown: pasted), replacementRange: selectedRange())
        return true
    }

    // MARK: Checkboxes

    /// Each checkbox on the lines in `range`: its character, whether it is ticked, and its box in the view.
    private func boxes(in range: NSRange) -> [(index: Int, done: Bool, box: NSRect)] {
        guard let layoutManager, let textContainer else { return [] }
        var out: [(index: Int, done: Bool, box: NSRect)] = []
        all.enumerateSubstrings(in: all.paragraphRange(for: range), options: .byParagraphs) { line, at, _, _ in
            guard let line, let marker = NoteText.lineMarker(of: line), case .check(let done) = marker.kind else { return }
            let index = at.location + marker.indent.utf16.count
            let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: index, length: 1), actualCharacterRange: nil)
            let mark = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
            let used = layoutManager.lineFragmentUsedRect(forGlyphAt: glyphs.location, effectiveRange: nil)
            let side = NoteLook.box * self.scale, origin = self.textContainerOrigin
            // Centred on the line's letters: the line's own spacing is under them.
            let letters = used.height - NoteLook.lineSpacing
            out.append((index, done, NSRect(x: origin.x + mark.minX, y: origin.y + used.minY + (letters - side) / 2, width: side, height: side)))
        }
        return out
    }

    private func box(at point: NSPoint) -> Int? {
        guard all.length > 0 else { return nil }
        let index = characterIndexForInsertion(at: point)
        let reach = -NoteLook.box / 4
        return boxes(in: NSRange(location: min(index, all.length), length: 0)).first { $0.box.insetBy(dx: reach, dy: reach).contains(point) }?.index
    }

    override func mouseDown(with event: NSEvent) {
        guard let index = box(at: convert(event.locationInWindow, from: nil)) else { return super.mouseDown(with: event) }
        window?.makeFirstResponder(self)
        if let edit = NoteText.toggleCheck(in: string, at: index, selection: selectedRange()) { apply(edit) }
    }

    override func mouseMoved(with event: NSEvent) {
        if box(at: convert(event.locationInWindow, from: nil)) != nil { NSCursor.pointingHand.set() } else { super.mouseMoved(with: event) }
    }

    func clickFirstBox() {
        guard let first = boxes(in: NSRange(location: 0, length: all.length)).first,
              let index = box(at: NSPoint(x: first.box.midX, y: first.box.midY)),
              let edit = NoteText.toggleCheck(in: string, at: index, selection: selectedRange()) else { return }
        apply(edit)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        drawDots(in: dirtyRect)
        drawTables(in: dirtyRect)
        super.draw(dirtyRect)
        guard let layoutManager, let textContainer else { return }
        if string.isEmpty {
            let font = NSFont.systemFont(ofSize: NoteLook.title * scale, weight: .bold)
            (L10n.tr("Start writing…") as NSString).draw(at: textContainerOrigin, withAttributes: [.font: font, .foregroundColor: faint])
            return
        }
        let origin = textContainerOrigin
        let glyphs = layoutManager.glyphRange(forBoundingRect: dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer)
        for box in boxes(in: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) { draw(box.box, done: box.done) }
    }

    private func drawDots(in rect: NSRect) {
        let pitch = NoteLook.dotPitch, size = NoteLook.dotSize
        ink.withAlphaComponent(NoteLook.dotAlpha).setFill()
        var y = (rect.minY / pitch).rounded(.down) * pitch + pitch / 2
        while y < rect.maxY {
            var x = (rect.minX / pitch).rounded(.down) * pitch + pitch / 2
            while x < rect.maxX {
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: size, height: size)).fill()
                x += pitch
            }
            y += pitch
        }
    }

    private func draw(_ box: NSRect, done: Bool) {
        let ring = NSBezierPath(ovalIn: box.insetBy(dx: 1, dy: 1))
        guard done else {
            ring.lineWidth = 1.2
            NSColor.secondaryLabelColor.setStroke()
            ring.stroke()
            return
        }
        NSColor.controlAccentColor.setFill()
        ring.fill()
        let tick = NSBezierPath()
        tick.move(to: NSPoint(x: box.minX + box.width * 0.30, y: box.minY + box.height * 0.52))
        tick.line(to: NSPoint(x: box.minX + box.width * 0.45, y: box.minY + box.height * 0.67))
        tick.line(to: NSPoint(x: box.minX + box.width * 0.71, y: box.minY + box.height * 0.36))
        tick.lineWidth = 1.6
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        NSColor.white.setStroke()
        tick.stroke()
    }

    // MARK: Styles

    func styleAll() {
        active = all.paragraphRange(for: NSRange(location: min(selectedRange().location, all.length), length: 0))
        style(NSRange(location: 0, length: all.length))
        typingAttributes = attributes(first: true, marker: nil)
        needsDisplay = true
    }

    /// After an edit: the lines it touched, from the one the caret was on to the one it is on now.
    func styleEdited() {
        let length = all.length, caret = min(selectedRange().location, length)
        let start = min(active.location, edited.location, caret), end = min(length, max(NSMaxRange(edited), caret))
        active = all.paragraphRange(for: NSRange(location: caret, length: 0))
        style(all.paragraphRange(for: NSRange(location: min(start, end), length: max(0, end - start))))
        // An empty line has no text to carry its look: what is typed next takes the body's, not the title's.
        if active.length == 0 { typingAttributes = attributes(first: active.location == 0, marker: nil) }
        needsDisplay = true
    }

    func caretMoved() {
        let now = all.paragraphRange(for: NSRange(location: min(selectedRange().location, all.length), length: 0))
        guard now != active else { return }
        let was = NSIntersectionRange(active, NSRange(location: 0, length: all.length))
        active = now
        style(was)
        style(now)
    }

    private func font(_ size: Double, _ weight: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: CGFloat(size) * scale, weight: weight) }

    private func attributes(first: Bool, marker: NoteText.Marker?) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = NoteLook.lineSpacing
        paragraph.paragraphSpacing = NoteLook.paragraphSpacing
        var base = font(NoteLook.body)
        if let marker {
            if case .heading(let level) = marker.kind {
                base = font(NoteLook.heading(level), .bold)
                paragraph.paragraphSpacingBefore = first ? 0 : NoteLook.headingSpacing
            } else {
                // Lines after the first start under the item's text.
                paragraph.headIndent = ((marker.indent + marker.mark) as NSString).size(withAttributes: [.font: base]).width + kern(marker)
            }
        } else if first {
            base = font(NoteLook.title, .bold)
            paragraph.paragraphSpacing = NoteLook.headingSpacing
        }
        return [.font: base, .foregroundColor: ink, .paragraphStyle: paragraph]
    }

    /// Room for the drawn checkbox, wider than the character it stands on.
    private func kern(_ marker: NoteText.Marker) -> CGFloat {
        guard case .check = marker.kind else { return 0 }
        let width = (NoteText.open as NSString).size(withAttributes: [.font: font(NoteLook.body)]).width
        return max(0, NoteLook.box * scale - width) + 2
    }

    /// `range` and the whole of a table it touches: one cell's width moves its column.
    private func withTables(_ range: NSRange) -> NSRange {
        [range.location, NSMaxRange(range)].reduce(range) { out, at in
            guard let table = NoteTable(at: min(at, all.length), in: string) else { return out }
            return NSUnionRange(out, all.paragraphRange(for: table.range))
        }
    }

    /// The tables with a row in `range`.
    private func tables(in range: NSRange) -> [NoteTable] {
        var out: [NoteTable] = [], at = range.location
        while at <= NSMaxRange(range), at < all.length {
            let line = all.paragraphRange(for: NSRange(location: at, length: 0))
            if let table = NoteTable(at: at, in: string) {
                out.append(table)
                at = max(NSMaxRange(line), NSMaxRange(table.range) + 1)
            } else {
                at = max(at + 1, NSMaxRange(line))
            }
        }
        return out
    }

    /// Bars out of sight and each cell's end moved to its column's: the grid is drawn over them (drawTables).
    private func style(_ table: NoteTable, in storage: NSTextStorage) {
        let height = CGFloat(NoteTable.rowHeight) * scale, padding = CGFloat(NoteTable.padding) * scale
        func paragraph(_ height: CGFloat) -> NSParagraphStyle {
            let style = NSMutableParagraphStyle()
            (style.minimumLineHeight, style.maximumLineHeight) = (height, height)
            style.lineBreakMode = .byClipping
            return style
        }
        for (n, row) in table.rows.enumerated() {
            let line = all.paragraphRange(for: row.range)
            if row.isRule {
                storage.setAttributes([.font: NSFont.systemFont(ofSize: CGFloat.leastNonzeroMagnitude + 0.01), .foregroundColor: NSColor.clear,
                                       .paragraphStyle: paragraph(0.1)], range: line)
                continue
            }
            let base = font(NoteLook.body, n == 0 ? .semibold : .regular)
            storage.addAttribute(.paragraphStyle, value: paragraph(height), range: line)
            storage.addAttribute(.baselineOffset, value: (height - (base.ascender - base.descender)) / 2, range: line)
            // The first line of a note is its title elsewhere; a heading cell reads as the table's.
            if n == 0 {
                storage.addAttribute(.font, value: base, range: line)
            }
            for bar in row.bars {
                storage.addAttributes([.font: font(NoteLook.body), .foregroundColor: NSColor.clear, .kern: padding], range: NSRange(location: bar, length: 1))
            }
        }
        // Between its bars, what a cell takes up.
        let drawn = table.rows.filter { !$0.isRule }
        let inner = drawn.map { row in
            zip(row.bars, row.bars.dropFirst()).map { NSRange(location: $0 + 1, length: $1 - $0 - 1) }
        }
        let widths = inner.map { cells in cells.map { Double(storage.attributedSubstring(from: $0).size().width / scale) } }
        let columns = NoteTable.columnWidths(widths)
        for (row, cells) in inner.enumerated() {
            for (n, cell) in cells.enumerated() {
                // An empty pair of bars has only the left one to widen.
                let end = NSMaxRange(cell) - 1
                let kern = CGFloat(columns[n] - widths[row][n]) * scale + (cell.length == 0 ? 2 : 1) * padding
                storage.addAttribute(.kern, value: kern, range: NSRange(location: end, length: 1))
            }
        }
    }

    private func drawTables(in rect: NSRect) {
        guard let layoutManager, let textContainer, all.length > 0 else { return }
        let origin = textContainerOrigin
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer)
        for table in tables(in: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) {
            func fragment(_ index: Int) -> (rect: NSRect, x: CGFloat) {
                let glyph = layoutManager.glyphIndexForCharacter(at: index)
                let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                return (line.offsetBy(dx: origin.x, dy: origin.y), origin.x + line.minX + layoutManager.location(forGlyphAt: glyph).x)
            }
            let rows = table.rows.filter { !$0.isRule }
            guard let head = rows.first, let foot = rows.last, let widest = rows.max(by: { $0.bars.count < $1.bars.count }) else { continue }
            let top = fragment(head.range.location).rect, bottom = fragment(foot.range.location).rect
            let bars = widest.bars.map { (fragment($0).x + 1).rounded() + 0.5 }
            guard let left = bars.first, let right = bars.last, right > left else { continue }
            let box = NSRect(x: left, y: top.minY.rounded() + 0.5, width: right - left, height: (bottom.maxY - top.minY).rounded())
            let outline = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: Design.Radius.menuRow).path(in: box).cgPath)
            NSColor(hex: NoteEditorView.paper).setFill()
            outline.fill()
            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            NSColor.quaternaryLabelColor.setFill()
            NSRect(x: box.minX, y: box.minY, width: box.width, height: top.height).fill()
            NSGraphicsContext.restoreGraphicsState()
            let lines = NSBezierPath()
            for x in bars.dropFirst().dropLast() {
                lines.move(to: NSPoint(x: x, y: box.minY))
                lines.line(to: NSPoint(x: x, y: box.maxY))
            }
            for row in rows.dropFirst() {
                let y = fragment(row.range.location).rect.minY.rounded() + 0.5
                lines.move(to: NSPoint(x: box.minX, y: y))
                lines.line(to: NSPoint(x: box.maxX, y: y))
            }
            NSColor.separatorColor.setStroke()
            lines.stroke()
            outline.stroke()
        }
    }

    private func style(_ touched: NSRange) {
        guard let storage = textStorage, touched.length > 0, !hasMarkedText() else { return }
        let range = withTables(touched)
        storage.beginEditing()
        all.enumerateSubstrings(in: range, options: .byParagraphs) { line, at, enclosing, _ in
            guard let line else { return }
            let marker = NoteText.lineMarker(of: line)
            let base = self.attributes(first: at.location == 0, marker: marker)
            storage.setAttributes(base, range: enclosing)
            let shows = NSIntersectionRange(at, self.active).length > 0
            for span in NoteText.spans(of: line) {
                let r = NSRange(location: at.location + span.range.location, length: span.range.length)
                self.style(span.look, r, marker: marker, shows: shows, in: storage)
            }
        }
        for table in tables(in: range) { style(table, in: storage) }
        storage.endEditing()
    }

    private func style(_ look: NoteText.Look, _ r: NSRange, marker: NoteText.Marker?, shows: Bool, in storage: NSTextStorage) {
        func traits(_ mask: NSFontTraitMask) {
            storage.enumerateAttribute(.font, in: r) { value, part, _ in
                guard let old = value as? NSFont else { return }
                storage.addAttribute(.font, value: NSFontManager.shared.convert(old, toHaveTrait: mask), range: part)
            }
        }
        switch look {
        case .heading: break
        case .quote: storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: r)
        case .finished:
            storage.addAttributes([.foregroundColor: faint, .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: r)
        case .mark:
            guard let marker, case .check = marker.kind else {
                storage.addAttribute(.foregroundColor, value: faint, range: r)
                return
            }
            // The box is drawn over its character (boxes(in:)).
            storage.addAttribute(.foregroundColor, value: NSColor.clear, range: r)
            storage.addAttribute(.kern, value: kern(marker), range: NSRange(location: r.location, length: 1))
        case .bold: traits(.boldFontMask)
        case .italic: traits(.italicFontMask)
        case .code:
            storage.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: NoteLook.body * scale, weight: .regular), range: r)
        case .syntax:
            if shows {
                storage.addAttribute(.foregroundColor, value: faint, range: r)
            } else {
                // Gone from the line, not from the text: the caret coming back shows it.
                storage.addAttributes([.foregroundColor: NSColor.clear, .font: NSFont.systemFont(ofSize: CGFloat.leastNonzeroMagnitude + 0.01)], range: r)
            }
        }
    }
}

/// Text Style, Checklist and Copy at a note's top right, on a chip of its paper so text scrolling under stays readable.
@MainActor
final class NoteBar: NSView {
    static let size = NSSize(width: 104, height: 32)
    var onStyle: () -> Void = {}
    var onChecklist: () -> Void = {}
    var onCopy: () -> Void = {}
    private let buttons = [ToolbarGlyphButton(), ToolbarGlyphButton(), ToolbarGlyphButton()]

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        layer?.cornerRadius = Design.Radius.popover
        layer?.cornerCurve = .continuous
        buttons.forEach(addSubview)
        buttons[0].action = { [weak self] in self?.onStyle() }
        buttons[1].action = { [weak self] in self?.onChecklist() }
        buttons[2].action = { [weak self] in
            self?.onCopy()
            self?.copied()
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func show(copySymbol: String = "square.on.square") {
        let fill = Design.Ink.glyphHover(light: !NoteEditorView.dark)
        let looks = [("textformat", L10n.tr("Text Style")), ("checklist", L10n.tr("Checklist")), (copySymbol, L10n.tr("Copy as Markdown"))]
        for (button, look) in zip(buttons, looks) {
            button.configure(symbol: look.0, image: nil, help: look.1, enabled: true, width: 32, iconSize: Design.TypeSize.body,
                             tint: .secondaryLabelColor, hover: NSColor(white: fill.white, alpha: fill.alpha), animated: true)
        }
    }

    func applyColors() {
        layer?.backgroundColor = NSColor(hex: NoteEditorView.paper).cgColor
        show()
    }

    /// The copy glyph turns to a checkmark for a moment, as the toolbar's link does.
    private func copied() {
        show(copySymbol: "checkmark")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.show() }
    }

    override func layout() {
        super.layout()
        for (n, button) in buttons.enumerated() { button.frame = NSRect(x: 2 + CGFloat(n) * 34, y: 3, width: 32, height: 26) }
    }
}
