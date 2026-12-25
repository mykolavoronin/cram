import AppKit
import SwiftUI

/// An answer's Markdown as text for a ChatTextView.
@MainActor
enum ChatText {
    /// A code block's ground, with the corners Cra draws everywhere.
    private final class CodeBlock: NSTextBlock {
        override func drawBackground(withFrame frame: NSRect, in view: NSView?, characterRange: NSRange, layoutManager: NSLayoutManager) {
            NSColor.labelColor.withAlphaComponent(CGFloat(Design.Ink.rowHover(light: true).alpha)).setFill()
            let path = RoundedRectangle(cornerRadius: ChatLook.codeRadius).path(in: frame).cgPath
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            context.addPath(path)
            context.fillPath()
        }
    }

    static func render(_ markdown: String, scale: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let blocks = ChatMarkdown.blocks(markdown)
        for (n, block) in blocks.enumerated() {
            let last = n == blocks.count - 1
            switch block {
            case .paragraph(let spans): append(spans, to: out, style: paragraph(), scale: scale, last: last)
            case .heading(let level, let spans):
                let style = paragraph()
                style.paragraphSpacingBefore = out.length == 0 ? 0 : ChatLook.paragraphSpacing / 2
                append(spans, to: out, style: style, size: ChatLook.heading(level), weight: .semibold, scale: scale, last: last)
            case .item(let mark, let depth, let spans):
                let style = paragraph()
                let left = CGFloat(depth) * ChatLook.indent * scale, text = left + ChatLook.indent * scale
                style.firstLineHeadIndent = left
                style.headIndent = text
                style.tabStops = [NSTextTab(textAlignment: .left, location: text)]
                if !last, case .item = blocks[n + 1] { style.paragraphSpacing = ChatLook.itemSpacing }
                // Lines of their own inside an item stay in it.
                let inside = spans.map { span in
                    var span = span
                    span.text = span.text.replacingOccurrences(of: "\n", with: "\u{2028}")
                    return span
                }
                append([.init(mark + "\t")] + inside, to: out, style: style, scale: scale, last: last)
            case .quote(let spans):
                let style = paragraph()
                (style.firstLineHeadIndent, style.headIndent) = (ChatLook.indent * scale, ChatLook.indent * scale)
                append(spans, to: out, style: style, color: .secondaryLabelColor, scale: scale, last: last)
            case .code(let code):
                let style = NSMutableParagraphStyle(), block = CodeBlock()
                block.setContentWidth(100, type: .percentageValueType)
                block.setWidth(ChatLook.codeInset, type: .absoluteValueType, for: .padding)
                block.setWidth(last ? 0 : ChatLook.paragraphSpacing, type: .absoluteValueType, for: .margin, edge: .maxY)
                style.textBlocks = [block]
                // The block ends with its last newline, also at the text's end.
                out.append(NSAttributedString(string: code + "\n", attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: ChatLook.code * scale, weight: .regular), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]))
            case .table(let rows): append(rows, to: out, scale: scale)
            case .rule:
                let style = paragraph()
                style.alignment = .center
                append([.init("· · ·")], to: out, style: style, color: .tertiaryLabelColor, scale: scale, last: last)
            }
        }
        return out
    }

    private static func paragraph() -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = ChatLook.lineSpacing
        style.paragraphSpacing = ChatLook.paragraphSpacing
        return style
    }

    private static func append(_ spans: [ChatMarkdown.Span], to out: NSMutableAttributedString, style: NSParagraphStyle, size: CGFloat = ChatLook.body,
                               weight: NSFont.Weight = .regular, color: NSColor = .labelColor, scale: CGFloat, last: Bool) {
        for span in spans {
            var font = span.code ? NSFont.monospacedSystemFont(ofSize: (size - 1) * scale, weight: weight)
                : NSFont.systemFont(ofSize: size * scale, weight: span.bold ? .semibold : weight)
            if span.italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
            if span.code { attributes[.backgroundColor] = NSColor.quaternaryLabelColor }
            if span.struck { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if let link = span.link.flatMap(URL.init(string:)) { attributes[.link] = link }
            out.append(NSAttributedString(string: span.text, attributes: attributes))
        }
        if !last { out.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: size * scale), .paragraphStyle: style])) }
    }

    private static func append(_ rows: [[[ChatMarkdown.Span]]], to out: NSMutableAttributedString, scale: CGFloat) {
        let table = NSTextTable()
        table.numberOfColumns = rows.first?.count ?? 0
        table.layoutAlgorithm = .automaticLayoutAlgorithm
        table.collapsesBorders = true
        table.hidesEmptyCells = false
        for (r, row) in rows.enumerated() {
            for (c, cell) in row.enumerated() {
                let block = NSTextTableBlock(table: table, startingRow: r, rowSpan: 1, startingColumn: c, columnSpan: 1)
                block.setWidth(6, type: .absoluteValueType, for: .padding)
                block.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY)
                block.setBorderColor(.separatorColor)
                let style = NSMutableParagraphStyle()
                style.textBlocks = [block]
                append(cell, to: out, style: style, weight: r == 0 ? .semibold : .regular, scale: scale, last: false)
            }
        }
    }
}

/// Text that can be selected and copied, whose newest words come in with a soft edge (CraCore ChatReveal). Its links open in tabs.
@MainActor
final class ChatTextView: NSTextView {
    private(set) var reveal = ChatReveal.whole(0)
    private var rendered = NSAttributedString()
    private var placed = NSAttributedString()
    private var fading = NSRange(location: 0, length: 0)
    var finished = true

    static func make() -> ChatTextView {
        // TextKit 1: code and tables are text blocks, and the fade is on temporary attributes.
        let storage = NSTextStorage(), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let view = ChatTextView(frame: .zero, textContainer: container)
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.linkTextAttributes = [.foregroundColor: NSColor.linkColor, .cursor: NSCursor.pointingHand]
        return view
    }

    /// The whole text at once, or, `flowing`, from where the edge is.
    func show(_ text: NSAttributedString, flowing: Bool) {
        rendered = text
        if !flowing || ReduceMotion.isOn { reveal = .whole(text.length) } else if finished { reveal = ChatReveal() }
        finished = !flowing
        put()
    }

    /// No more comes: the edge runs out over the end.
    func finish() { finished = true }

    var isRevealing: Bool { !reveal.isDone(length: rendered.length) && !(!finished && Int(reveal.edge) >= rendered.length) }

    /// One frame. True when more of the text is laid out than before.
    func step(_ elapsed: Double) -> Bool {
        let before = textStorage?.length ?? 0
        reveal.advance(elapsed, length: rendered.length, finished: finished)
        put()
        return (textStorage?.length ?? 0) != before
    }

    private func put() {
        guard let textStorage, let layoutManager else { return }
        let shown = rendered.length == 0 ? rendered : rendered.attributedSubstring(from: NSRange(location: 0, length: reveal.laidOut(rendered.string as NSString)))
        if !placed.isEqual(to: shown) {
            // Only what is new: what stands keeps its layout and the person's selection. Compared with what was put there, not
            // with the storage, which swaps in fonts of its own for emoji.
            var same = 0
            let limit = min(placed.length, shown.length)
            while same < limit {
                var a = NSRange(), b = NSRange()
                let left = NSRange(location: same, length: limit - same)
                let old = placed.attributes(at: same, longestEffectiveRange: &a, in: left)
                let new = shown.attributes(at: same, longestEffectiveRange: &b, in: left)
                let run = NSRange(location: same, length: min(a.length, b.length))
                guard run.length > 0, NSDictionary(dictionary: old).isEqual(to: new),
                      (placed.string as NSString).substring(with: run) == (shown.string as NSString).substring(with: run) else { break }
                same += run.length
            }
            placed = shown
            textStorage.beginEditing()
            textStorage.replaceCharacters(in: NSRange(location: same, length: textStorage.length - same),
                                          with: shown.attributedSubstring(from: NSRange(location: same, length: shown.length - same)))
            textStorage.endEditing()
        }
        let whole = NSRange(location: 0, length: textStorage.length)
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSIntersectionRange(fading, whole))
        let soft = reveal.fading(textStorage.length)
        fading = NSRange(location: soft.lowerBound, length: soft.count)
        for at in soft {
            let color = textStorage.attribute(.foregroundColor, at: at, effectiveRange: nil) as? NSColor ?? .labelColor
            layoutManager.addTemporaryAttribute(.foregroundColor, value: color.withAlphaComponent(color.alphaComponentIfKnown * CGFloat(reveal.alpha(at: at))),
                                                forCharacterRange: NSRange(location: at, length: 1))
        }
    }

    func height(width: CGFloat) -> CGFloat {
        guard let layoutManager, let textContainer else { return 0 }
        if frame.width != width { setFrameSize(NSSize(width: width, height: frame.height)) }
        layoutManager.ensureLayout(for: textContainer)
        return ceil(layoutManager.usedRect(for: textContainer).height)
    }

    /// From the top of its first line to the foot of its last, without the space that follows a line: what a bubble centres.
    func wordsHeight(width: CGFloat) -> CGFloat {
        let whole = height(width: width)
        guard let layoutManager, let textStorage, textStorage.length > 0, layoutManager.numberOfGlyphs > 0 else { return whole }
        let last = layoutManager.numberOfGlyphs - 1
        let line = layoutManager.lineFragmentRect(forGlyphAt: last, effectiveRange: nil)
        let font = textStorage.attribute(.font, at: textStorage.length - 1, effectiveRange: nil) as? NSFont
        return min(whole, ceil(line.minY + layoutManager.location(forGlyphAt: last).y - (font?.descender ?? 0)))
    }

    /// The width its longest line takes, for a bubble.
    func naturalWidth(limit: CGFloat) -> CGFloat {
        ceil(rendered.boundingRect(with: NSSize(width: limit, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).width) + 1
    }

    override func clicked(onLink link: Any, at charIndex: Int) {
        guard let url = (link as? URL)?.absoluteString, ChatMarkdown.opens(url) else { return }
        (window?.windowController as? MainWindowController)?.openTab(url)
    }

    /// Scrolls the chat, not this text.
    override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
}

private extension NSColor {
    /// A catalog colour has its alpha only once it is a colour in some space.
    var alphaComponentIfKnown: CGFloat { usingColorSpace(.sRGB)?.alphaComponent ?? 1 }
}
