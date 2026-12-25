import AppKit
import CraCore

/// Over a row on cards that a dragged tab rests on (SidebarAddSlot): the row's icon and name, and a slot at its end that the
/// dragged tab, off the pointer, shrinks into.
@MainActor
final class AddSlotView: NSView {
    struct Shown {
        var icon: NSImage?
        var flip = false
        var title: String
    }

    private let icon = SidebarFaviconView.tabRow()
    private let title = NSTextField.sidebarLabel(size: Design.TypeSize.rowTitle)
    private let slot = NSView()
    private let card = NSView()
    private let cardIcon = SidebarFaviconView(size: SidebarAddSlot.icon)
    private let cardTitle = NSTextField.sidebarLabel(size: SidebarAddSlot.textSize, weight: .medium)
    /// Where the dragged tab floated, in this view; nil flies nothing.
    private var from: CGRect?
    private var arrived = false

    init(target: Shown, dragged: Shown, from: CGRect?, colors: SidebarColors) {
        self.from = from
        super.init(frame: .zero)
        wantsLayer = true
        icon.show(target.icon, flip: target.flip, colors: colors)
        title.stringValue = target.title
        cardIcon.show(dragged.icon, flip: dragged.flip, colors: colors)
        cardTitle.stringValue = dragged.title
        for label in [title, cardTitle] {
            label.textColor = colors.textPrimary
            label.lineBreakMode = .byClipping
        }
        for v in [slot, card] { v.wantsLayer = true }
        slot.layer?.cornerCurve = .continuous
        card.layer?.cornerCurve = .continuous
        slot.layer?.cornerRadius = max(0, CraMetrics.rowCorner - SidebarAddSlot.inset)
        slot.layer?.backgroundColor = colors.textPrimary.withAlphaComponent(SidebarAddSlot.slotInk).cgColor
        card.layer?.cornerRadius = max(0, CraMetrics.rowCorner - SidebarAddSlot.cardInset)
        card.layer?.backgroundColor = colors.selectedFill.cgColor
        // The open row's soft shadow: whatever is lifted in the sidebar sits at one height.
        card.layer?.shadowOpacity = Float(SidebarRowShadow.layerOpacity)
        card.layer?.shadowRadius = SidebarRowShadow.layerRadius
        card.layer?.shadowOffset = CGSize(width: 0, height: SidebarRowShadow.layerOffsetHeight(contentsFlipped: true))
        card.addSubview(cardIcon)
        card.addSubview(cardTitle)
        for v in [icon, title, slot, card] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        let to = SidebarAddSlot.card(in: bounds), start = 10 + CraMetrics.favicon + 9
        icon.frame = NSRect(x: 10, y: (bounds.height - CraMetrics.favicon) / 2, width: CraMetrics.favicon, height: CraMetrics.favicon)
        title.frame = NSRect(x: start - SidebarText.inset, y: (bounds.height - 17) / 2, width: max(0, to.minX - start), height: 17)
        slot.frame = SidebarAddSlot.slot(in: bounds)
        guard !arrived, bounds.width > 0 else {
            card.frame = to
            placeCard(to.size)
            return
        }
        arrived = true
        placeCard(to.size)
        guard !ReduceMotion.isOn, let from else {
            card.frame = to
            return
        }
        card.frame = from
        slot.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = SidebarAddSlot.fly
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            card.animator().frame = to
            slot.animator().alphaValue = 1
        }
    }

    /// The small tab's icon and name sit as they do at rest, and stay at its left as it shrinks.
    private func placeCard(_ size: CGSize) {
        let side = SidebarAddSlot.icon, x = SidebarAddSlot.iconLeading + side + SidebarAddSlot.titleGap
        let height = cardTitle.intrinsicContentSize.height
        cardIcon.frame = NSRect(x: SidebarAddSlot.iconLeading, y: (size.height - side) / 2, width: side, height: side)
        cardTitle.frame = NSRect(x: x - SidebarText.inset, y: (size.height - height) / 2,
                                 width: max(0, size.width - x - SidebarAddSlot.titleGap), height: height)
        for v in [cardIcon, cardTitle] { v.autoresizingMask = [.minYMargin, .maxYMargin] }
    }

    /// Let go, or gone on to another row: the row's own icon and name are back at once, and the slot fades.
    func leave() {
        icon.isHidden = true
        title.isHidden = true
        guard !ReduceMotion.isOn, window != nil else { return removeFromSuperview() }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = SidebarAddSlot.fade
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in MainActor.assumeIsolated { self?.removeFromSuperview() } })
    }
}

/// Dia's gap under a row that takes the drag says so.
extension DragGapRowView {
    static func hint(colors: SidebarColors) -> NSTextField {
        let label = NSTextField.sidebarLabel(size: SidebarAddSlot.textSize, weight: .medium)
        label.stringValue = L10n.tr("Drop to Add")
        label.alignment = .center
        label.textColor = colors.textPrimary.withAlphaComponent(SidebarAddSlot.hintInk)
        return label
    }
}
