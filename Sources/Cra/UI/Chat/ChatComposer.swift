import AppKit
import SwiftUI

/// The field at a chat's foot: the page that goes along, the question, a + with everything that can be set, and Send, which is
/// Stop while an answer is written.
@MainActor
final class ChatComposer: NSView, NSTextViewDelegate {
    var onSend: (String) -> Void = { _ in }
    var onStop: () -> Void = {}
    var onHeight: () -> Void = {}
    var makeMenu: () -> NSMenu = { NSMenu() }
    var onDropPages: () -> Void = {}
    /// What the + holds; an Autopilot page says its own.
    var menuHelp = L10n.tr("Pages, Files, Model and Thinking") { didSet { applyColors() } }
    /// The chip pressed: what the tab holds, in its card.
    var onOpenPages: (NSView) -> Void = { _ in }

    var onDropFiles: () -> Void = {}
    var onOpenFiles: (NSView) -> Void = { _ in }
    /// Files dropped on the field.
    var onAttach: ([URL]) -> Void = { _ in }

    let field: ChatField
    private let scroll = NSScrollView()
    private let plus = ToolbarGlyphButton()
    private let send = ChatSendButton()
    private let chip = ChatPageChip(), fileChip = ChatPageChip()
    private var pages: String?
    private var files: [ChatFile] = []
    private var answering = false

    init() {
        field = ChatField.make()
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = ChatLook.fieldRadius
        layer?.cornerCurve = .continuous
        field.delegate = self
        field.onReturn = { [weak self] in self?.submit() }
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = field
        plus.action = { [weak self] in self?.openMenu() }
        send.onPress = { [weak self] in
            guard let self else { return }
            if answering { onStop() } else { submit() }
        }
        chip.onRemove = { [weak self] in self?.onDropPages() }
        chip.onOpen = { [weak self] in self.map { $0.onOpenPages($0.chip) } }
        fileChip.removeHelp = L10n.tr("Remove the Files")
        fileChip.isHidden = true
        fileChip.onRemove = { [weak self] in self?.onDropFiles() }
        fileChip.onOpen = { [weak self] in self.map { $0.onOpenFiles($0.fileChip) } }
        [scroll, plus, send, chip, fileChip].forEach(addSubview)
        registerForDraggedTypes([.fileURL])
        // The words take text; a file dropped on them is the composer's.
        field.unregisterDraggedTypes()
        applyColors()
        update()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // MARK: What it shows

    func show(pages: String?, icons: [NSImage] = [], answering: Bool, placeholder: String, accent: NSColor) {
        field.placeholder = placeholder
        send.accent = accent
        let resized = (pages == nil) != (self.pages == nil)
        (self.pages, self.answering) = (pages, answering)
        chip.isHidden = pages == nil
        if let pages { chip.show(pages, icons: icons) }
        update()
        needsLayout = true
        if resized { onHeight() }
    }

    func show(files: [ChatFile]) {
        guard files != self.files else { return }
        let resized = files.isEmpty != self.files.isEmpty
        self.files = files
        fileChip.isHidden = files.isEmpty
        if let label = ChatFile.label(files) {
            fileChip.show(label, icons: files.prefix(TabPill.icons).map { NSWorkspace.shared.icon(forFile: $0.path) })
        }
        needsLayout = true
        if resized { onHeight() }
    }

    // MARK: Files dropped

    private func urls(_ sender: NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { urls(sender).isEmpty ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = urls(sender)
        guard !urls.isEmpty else { return false }
        onAttach(urls)
        return true
    }

    private func update() {
        send.show(stop: answering, enabled: answering || !field.string.allSatisfy(\.isWhitespace))
    }

    var text: String {
        get { field.string }
        set {
            field.string = newValue
            field.setSelectedRange(NSRange(location: (newValue as NSString).length, length: 0))
            textDidChange(Notification(name: NSText.didChangeNotification))
        }
    }

    func submit() {
        let text = field.string
        guard !answering, !text.allSatisfy(\.isWhitespace) else { return }
        onSend(text)
    }

    func textDidChange(_ notification: Notification) {
        update()
        field.needsDisplay = true
        onHeight()
    }

    func openMenu() {
        makeMenu().popUp(positioning: nil, at: NSPoint(x: plus.bounds.minX, y: plus.bounds.maxY + 6), in: plus)
    }

    // MARK: Layout

    private static let rowHeight = ChatLook.buttonSide + 2 * ChatLook.fieldInset

    private var chipSpace: CGFloat { pages == nil && files.isEmpty ? 0 : ChatLook.chipHeight + 4 }

    private func fieldWidth(_ width: CGFloat) -> CGFloat { max(40, width - ChatLook.textInset - 2 * ChatLook.buttonSide - 2 * ChatLook.buttonGap - ChatLook.fieldInset) }

    func height(width: CGFloat) -> CGFloat {
        let line = field.lineHeight, text = min(field.height(width: fieldWidth(width)), line * CGFloat(ChatLook.fieldLines))
        return chipSpace + max(Self.rowHeight, text + Self.rowHeight - line)
    }

    override func layout() {
        super.layout()
        let inset = ChatLook.fieldInset, side = ChatLook.buttonSide
        let foot = bounds.height - inset - side
        // Both chips share a narrow field.
        let room = bounds.width - 2 * inset, both = pages != nil && !files.isEmpty, most = both ? (room - ChatLook.buttonGap) / 2 : room
        chip.frame = NSRect(x: inset, y: inset, width: min(chip.width, most), height: ChatLook.chipHeight)
        fileChip.frame = NSRect(x: pages == nil ? inset : chip.frame.maxX + ChatLook.buttonGap, y: inset, width: min(fileChip.width, most), height: ChatLook.chipHeight)
        send.frame = NSRect(x: bounds.width - inset - side, y: foot, width: side, height: side)
        plus.frame = NSRect(x: send.frame.minX - ChatLook.buttonGap - side, y: foot, width: side, height: side)
        let pad = (Self.rowHeight - field.lineHeight) / 2
        let width = fieldWidth(bounds.width)
        scroll.frame = NSRect(x: ChatLook.textInset, y: chipSpace + pad, width: width, height: max(0, bounds.height - chipSpace - 2 * pad))
        field.setFrameSize(NSSize(width: width, height: max(scroll.frame.height, field.height(width: width))))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        let light = !NoteEditorView.dark, hover = Design.Ink.glyphHover(light: light)
        layer?.backgroundColor = ChatInk.raised.cgColor
        layer?.setCardShadow()
        plus.configure(symbol: "plus", image: nil, help: menuHelp, enabled: true, width: ChatLook.buttonSide,
                       iconSize: Design.TypeSize.rowTitle, tint: .secondaryLabelColor, hover: NSColor(white: hover.white, alpha: hover.alpha))
        plus.cornerRadius = ChatLook.buttonSide / 2
    }

    /// A click beside the words writes in the field.
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
}

private extension CALayer {
    /// The shade a popover has, so the field floats over the words that pass under it.
    func setCardShadow() {
        let shadow = Design.Shadow.popover
        shadowColor = NSColor.black.cgColor
        shadowOpacity = Float(shadow.opacity) / 3
        shadowRadius = shadow.radius
        shadowOffset = CGSize(width: 0, height: shadow.y)
    }
}

/// Return sends, ⇧Return starts a line.
@MainActor
final class ChatField: NSTextView {
    var onReturn: () -> Void = {}
    var placeholder = "" { didSet { if placeholder != oldValue { needsDisplay = true; setAccessibilityLabel(placeholder) } } }

    static func make() -> ChatField {
        let storage = NSTextStorage(), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let view = ChatField(frame: .zero, textContainer: container)
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.font = .systemFont(ofSize: ChatLook.body)
        view.textColor = .labelColor
        return view
    }

    var lineHeight: CGFloat { layoutManager.map { ceil($0.defaultLineHeight(for: .systemFont(ofSize: ChatLook.body))) } ?? ChatLook.body }

    func height(width: CGFloat) -> CGFloat {
        guard let layoutManager, let textContainer else { return lineHeight }
        if frame.width != width { setFrameSize(NSSize(width: width, height: frame.height)) }
        layoutManager.ensureLayout(for: textContainer)
        return max(lineHeight, ceil(layoutManager.usedRect(for: textContainer).height))
    }

    override func insertNewline(_ sender: Any?) {
        if NSApp.currentEvent?.modifierFlags.contains(.shift) == true { insertLineBreak(sender) } else { onReturn() }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !hasMarkedText() else { return }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        (placeholder as NSString).draw(in: NSRect(x: 0, y: 0, width: bounds.width, height: lineHeight), withAttributes: [
            .font: NSFont.systemFont(ofSize: ChatLook.body), .foregroundColor: NSColor.placeholderTextColor, .paragraphStyle: style])
    }
}

/// Send, a filled circle in the space's colour. The arrow turns into a square while an answer is written.
@MainActor
final class ChatSendButton: NSView {
    var onPress: () -> Void = {}
    var accent = NSColor.controlAccentColor { didSet { if accent != oldValue { fill() } } }
    private let glyph = NSImageView()
    private var stop = false, enabled = false, symbol = ""

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = ChatLook.buttonSide / 2
        glyph.imageScaling = .scaleNone
        glyph.setAccessibilityElement(false)
        addSubview(glyph)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(stop: Bool, enabled: Bool) {
        let popped = enabled && !self.enabled
        (self.stop, self.enabled) = (stop, enabled)
        let name = stop ? "stop.fill" : "arrow.up"
        if name != symbol {
            let image = SidebarSymbols.image(name, size: stop ? Design.TypeSize.caption : Design.TypeSize.body, weight: .bold)
            if symbol.isEmpty { glyph.image = image } else { glyph.swapSymbol(image) }
            symbol = name
        }
        fill()
        // It wakes up with the first letter.
        if popped, window != nil, !ReduceMotion.isOn { spring(from: 0.8, Design.Motion.lively) }
    }

    private func fill() {
        let hover = Design.Ink.glyphHover(light: !NoteEditorView.dark)
        SidebarHoverFade.fill((enabled ? accent : NSColor(white: hover.white, alpha: hover.alpha)).cgColor, on: layer, fade: .field)
        let light = (HexColor.luminance(Color(nsColor: accent).hexString) ?? 0) > 0.6
        glyph.contentTintColor = enabled ? (light ? .black : .white) : .tertiaryLabelColor
    }

    override func layout() {
        super.layout()
        glyph.frame = bounds
    }

    private func spring(from: CGFloat, _ spring: Design.Spring) {
        guard let layer else { return }
        // Round its middle: a layer-backed view's layer turns about its corner.
        func scaled(_ s: CGFloat) -> CATransform3D {
            let move = CATransform3DMakeTranslation(bounds.midX * (1 - s), bounds.midY * (1 - s), 0)
            return CATransform3DScale(move, s, s, 1)
        }
        let pop = CASpringAnimation(keyPath: "transform", spring: spring)
        pop.fromValue = scaled(from)
        pop.toValue = CATransform3DIdentity
        layer.add(pop, forKey: "pop")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard enabled, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        if !ReduceMotion.isOn { spring(from: 0.88, Design.Motion.quick) }
        onPress()
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { stop ? L10n.tr("Stop") : L10n.tr("Send") }
    override func isAccessibilityEnabled() -> Bool { enabled }
    override func accessibilityPerformPress() -> Bool {
        guard enabled else { return false }
        onPress()
        return true
    }
}

/// The page, or the number of tabs, that goes along with the question: the icons on their cards as in the tab's pill, the name,
/// and a ✕ to leave it out. A click shows all that the tab holds.
@MainActor
final class ChatPageChip: NSView, PointerHovering {
    var onRemove: () -> Void = {}
    var onOpen: () -> Void = {}
    var removeHelp = L10n.tr("Don’t Read the Page") { didSet { applyColors() } }
    private var icons: [NSImage] = []
    private let icon = NSImageView(), label = NSTextField(labelWithString: ""), remove = ToolbarGlyphButton()
    private var hovering = false { didSet { if hovering != oldValue { fill(animated: true) } } }

    func show(_ title: String, icons: [NSImage]) {
        label.stringValue = title
        if icons != self.icons || icon.image == nil {
            self.icons = icons
            icon.image = icons.isEmpty ? SidebarSymbols.image("doc.text", size: Design.TypeSize.caption) : Self.stack(icons)
        }
        needsLayout = true
    }

    /// `icons` on their cards, one over the next.
    static func stack(_ icons: [NSImage]) -> NSImage {
        let side = TabPill.card, step = TabPill.step
        return NSImage(size: NSSize(width: side + step * CGFloat(icons.count - 1), height: side), flipped: false) { _ in
            for (n, icon) in icons.enumerated().reversed() { TabIcons.drawCard(icon, in: NSRect(x: CGFloat(n) * step, y: 0, width: side, height: side)) }
            return true
        }
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = ChatLook.chipHeight / 2
        layer?.cornerCurve = .continuous
        icon.contentTintColor = .secondaryLabelColor
        icon.imageScaling = .scaleNone
        label.font = .systemFont(ofSize: ChatLook.small)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        remove.action = { [weak self] in self?.onRemove() }
        remove.cornerRadius = ChatLook.chipHeight / 2
        [icon, label, remove].forEach(addSubview)
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private var iconWidth: CGFloat { max(ChatLook.chipHeight, (icon.image?.size.width ?? 0) + 8) }
    /// A long title is cut here, and only here.
    static let widest: CGFloat = 260
    var width: CGFloat { min(Self.widest, label.wholeWidth + iconWidth + ChatLook.chipHeight + 4) }

    private func fill(animated: Bool) {
        let light = !NoteEditorView.dark, ink = hovering ? Design.Ink.glyphHover(light: light) : Design.Ink.rowHover(light: light)
        SidebarHoverFade.fill(NSColor(white: ink.white, alpha: ink.alpha).cgColor, on: layer, fade: animated ? .field : nil)
    }

    private func applyColors() {
        fill(animated: false)
        let hover = Design.Ink.glyphHover(light: !NoteEditorView.dark)
        remove.configure(symbol: "xmark", image: nil, help: removeHelp, enabled: true, width: ChatLook.chipHeight,
                         iconSize: Design.TypeSize.badge, tint: .tertiaryLabelColor, hover: NSColor(white: hover.white, alpha: hover.alpha))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func layout() {
        super.layout()
        let side = ChatLook.chipHeight, height = label.intrinsicContentSize.height
        icon.frame = NSRect(x: 0, y: 0, width: iconWidth, height: side)
        remove.frame = NSRect(x: bounds.width - side, y: 0, width: side, height: side)
        label.frame = NSRect(x: iconWidth + 2, y: (side - height) / 2, width: max(0, bounds.width - iconWidth - side - 2), height: height)
    }

    // MARK: Pressed

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) { hovering = inside }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }
    /// The words and icons are part of the chip; the ✕ takes its own clicks.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, let hit = super.hitTest(point) else { return nil }
        return hit === remove || hit.isDescendant(of: remove) ? hit : self
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { onOpen() } }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { label.stringValue }
    override func accessibilityPerformPress() -> Bool {
        onOpen()
        return true
    }
}
