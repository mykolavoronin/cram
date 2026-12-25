import AppKit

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
        MenuItems.add(menu, L10n.tr("Bold")) { [weak self] in self?.toggle("**") }
        MenuItems.add(menu, L10n.tr("Italic")) { [weak self] in self?.toggle("*") }
        MenuItems.add(menu, L10n.tr("Code")) { [weak self] in self?.toggle("`") }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bar.bounds.maxY + 4), in: bar)
    }

    /// Scenarios: `type:<text>` at the caret as keys do (`\n` is Return), `check`, `click` on the first checkbox; then what the page holds.
    func debug(_ step: String) -> String {
        if step.hasPrefix("type:") {
            focus()
            for c in step.dropFirst(5).replacingOccurrences(of: "\\n", with: "\n") {
                if c == "\n" { text.insertNewline(nil) } else { text.insertText(String(c), replacementRange: text.selectedRange()) }
            }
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

    override func insertNewline(_ sender: Any?) {
        if let edit = NoteText.returnKey(in: string, selection: selectedRange()) { apply(edit) } else { super.insertNewline(sender) }
    }

    override func insertText(_ insert: Any, replacementRange: NSRange) {
        if insert as? String == " ", !hasMarkedText(), let edit = NoteText.space(in: string, selection: selectedRange()) {
            apply(edit)
        } else {
            super.insertText(insert, replacementRange: replacementRange)
        }
    }

    override func insertTab(_ sender: Any?) {
        if let edit = NoteText.indent(in: string, selection: selectedRange(), out: false) { apply(edit) } else { super.insertTab(sender) }
    }

    override func insertBacktab(_ sender: Any?) {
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
        super.insertText(NoteText.display(fromMarkdown: pasted), replacementRange: selectedRange())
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

    private func style(_ range: NSRange) {
        guard let storage = textStorage, range.length > 0, !hasMarkedText() else { return }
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
