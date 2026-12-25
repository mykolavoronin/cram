import AppKit

/// The command bar turning into the chat's field: a card with the question leaves the bar's place and settles on the field
/// (the shared Settle spring), which shows once the card is there. With Reduce Motion the field is just there.
@MainActor
enum ChatFlight {
    static func fly(_ question: String, from start: NSRect, to composer: ChatComposer) {
        guard !ReduceMotion.isOn, let window = composer.window, let content = window.contentView, start.width > 0, start.height > 0 else { return }
        let end = composer.convert(composer.bounds, to: content)
        let from = content.convert(window.convertFromScreen(start), from: nil)
        let card = ChatFlightCard(question)
        card.frame = end
        content.addSubview(card)
        guard let layer = card.layer else { return card.removeFromSuperview() }
        composer.alphaValue = 0
        let spring = Design.Motion.settle
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak card, weak composer] in
            composer?.alphaValue = 1
            card?.removeFromSuperview()
        }
        let anchor = layer.anchorPoint
        let move = CASpringAnimation(keyPath: "position", spring: spring)
        move.fromValue = NSPoint(x: from.minX + anchor.x * from.width, y: from.minY + anchor.y * from.height)
        move.toValue = NSPoint(x: end.minX + anchor.x * end.width, y: end.minY + anchor.y * end.height)
        let size = CASpringAnimation(keyPath: "bounds.size", spring: spring)
        size.fromValue = from.size
        size.toValue = end.size
        layer.add(move, forKey: "fly.move")
        layer.add(size, forKey: "fly.size")
        CATransaction.commit()
    }
}

/// What flies: the field's paper, corner and words.
@MainActor
private final class ChatFlightCard: NSView {
    private let label: NSTextField

    init(_ question: String) {
        label = NSTextField(labelWithString: question)
        super.init(frame: .zero)
        wantsLayer = true
        let light = !NoteEditorView.dark, line = Design.Ink.separator(light: light), shadow = Design.Shadow.popover
        layer?.cornerRadius = ChatLook.fieldRadius
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor(hex: NoteEditorView.paper).cgColor
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(white: line.white, alpha: line.alpha).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = Float(shadow.opacity)
        layer?.shadowRadius = shadow.radius
        layer?.shadowOffset = CGSize(width: 0, height: shadow.y)
        label.font = .systemFont(ofSize: ChatLook.body)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height, x = ChatLook.fieldInset + ChatLook.buttonSide + 6
        label.frame = NSRect(x: x, y: (bounds.height - height) / 2, width: max(0, bounds.width - 2 * x), height: height)
    }

    /// Clicks go to what is under it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
