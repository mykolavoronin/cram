import AppKit
import SwiftUI

/// Connect Your Apps: the cards of what is connected in a fan, a row for each app, and the switch that connects them by itself.
/// What it says and offers is CraCore's ConnectPage; the connections are ConnectedAppsService.
@MainActor
final class ConnectView: NSView {
    var onAppearanceChange: () -> Void = {}

    private let scroll = NSScrollView()
    private let page = ConnectColumn()
    private let fan = ConnectFan()
    private let title = NSTextField(labelWithString: ConnectPage.title)
    private let subtitle = NSTextField(wrappingLabelWithString: L10n.tr("Then ask about your day, your mail or a file in any chat."))
    private let rows: [ConnectRow]
    private let automatic = NSSwitch()
    private let automaticTitle = NSTextField(wrappingLabelWithString: L10n.tr("Connect the apps I’m signed in to"))
    private let explanation = NSTextField(wrappingLabelWithString: "")
    private let tryIt = ConnectButton()
    private var accent = NSColor.controlAccentColor
    private var service: ConnectedAppsService { .shared }

    init() {
        rows = ConnectedApp.all.map { ConnectRow($0) }
        super.init(frame: .zero)
        wantsLayer = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = page
        addSubview(scroll)
        title.font = .systemFont(ofSize: ConnectPage.titleSize, weight: .bold)
        subtitle.font = .systemFont(ofSize: ChatLook.body)
        automaticTitle.font = .systemFont(ofSize: ChatLook.body, weight: .semibold)
        explanation.font = .systemFont(ofSize: ChatLook.small)
        for label in [title, subtitle] { label.alignment = .center }
        for label in [subtitle, explanation] { label.textColor = .secondaryLabelColor }
        automatic.target = self
        automatic.action = #selector(switched)
        automatic.setAccessibilityLabel(automaticTitle.stringValue)
        for row in rows { row.onPress = { [weak self, app = row.app] in self?.press(app.id) } }
        tryIt.onPress = { [weak self] in self?.ask() }
        ([fan, title, subtitle, automatic, automaticTitle, explanation, tryIt] + rows).forEach(page.addSubview)
        applyColors()
        // Any profile's change comes by; what is shown is this window's.
        observeChanges(for: self, of: { view in ConnectedApp.all.map { view.service.state($0.id, profile: view.profile) } + [view.service.apps.isAutomatic ? .on : .off] }) { view, _ in
            view.update(animated: true)
        }
        update(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    // MARK: Its window

    private var app: AppDelegate? { NSApp.delegate as? AppDelegate }
    private var main: MainWindowController? { window?.windowController as? MainWindowController }
    /// The profile whose sign-ins it is about: that of the space it is shown in.
    private var profile: UUID? { main.flatMap { $0.store.profileID(space: $0.focusedSpace.id) } }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // A turn later its tab is the one in front.
        DispatchQueue.main.async { [weak self] in
            guard let self, let main else { return }
            accent = NSColor(hex: main.focusedSpace.theme.accentSource(systemDark: SystemAppearance.shared.isDark))
            applyColors()
            onAppearanceChange()
            update(animated: false)
        }
    }

    // MARK: Pressed

    private func press(_ id: ConnectedApp.ID) {
        let profile = profile
        switch ConnectPage.row(.app(id), service.state(id, profile: profile)).offer {
        case .connect, .tryAgain:
            let seen = app?.openAddresses(profile: profile) ?? []
            Task { await service.connect(id, profile: profile, seen: seen) }
        case .disconnect: service.disconnect(id, profile: profile)
        case .signIn:
            guard let main else { return }
            _ = main.store.createTab(url: ConnectedApp.app(id).address, title: ConnectedApp.app(id).name, select: true, window: main.windowID)
            main.refresh()
        case .wait: break
        }
    }

    @objc private func switched() {
        let on = automatic.state == .on, profile = profile, open = app?.openAddresses(profile: profile) ?? []
        Task { await service.setAutomatic(on, open: open, profile: profile) }
    }

    private var connected: [ConnectedApp.ID] { ConnectedApp.all.map(\.id).filter { ConnectPage.isOn(service.state($0, profile: profile)) } }

    private func ask() {
        guard let question = ConnectPage.question(connected) else { return }
        main?.newChatTab(asking: question)
    }

    // MARK: What it shows

    private func update(animated: Bool) {
        let profile = profile
        for row in rows {
            let state = service.state(row.app.id, profile: profile)
            row.show(ConnectPage.row(row.app, state), animated: animated)
            if ConnectPage.isOn(state) {
                ConnectIcons.want(row.app.id) { [weak self] in
                    row.redrawIcon()
                    self?.fan.redraw()
                }
            }
        }
        fan.show(connected, animated: animated)
        automatic.state = service.apps.isAutomatic ? .on : .off
        explanation.stringValue = ConnectPage.explanation(tool: app.flatMap { ChatModel.engine($0.store.settings)?.title })
        tryIt.isHidden = connected.isEmpty
        tryIt.show(L10n.tr("Try a Question"), .filled(accent), animated: animated)
        needsLayout = true
    }

    /// The page's ground, which the toolbar over it takes too: a chat's.
    var paper: String { Color(nsColor: ChatInk.ground(accent)).hexString }

    private func applyColors() {
        layer?.backgroundColor = ChatInk.ground(accent).cgColor
        for row in rows { row.accent = accent }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
        update(animated: false)
        onAppearanceChange()
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        scroll.frame = bounds
        let width = scroll.contentView.bounds.width, inset = ChatLook.inset(width: width), column = max(0, width - 2 * inset)
        var y = ChatLook.topInset
        /// `view` next, as tall as it says.
        func place(_ view: NSView, x: CGFloat = 0, width: CGFloat, height: CGFloat, below: CGFloat) {
            view.frame = NSRect(x: inset + x, y: y, width: width, height: height)
            y += height + below
        }
        place(fan, width: column, height: ConnectPage.headHeight, below: ConnectPage.rowInset)
        place(title, width: column, height: title.intrinsicContentSize.height, below: ChatLook.pillGap / 2)
        place(subtitle, width: column, height: subtitle.wrapped(column), below: ConnectPage.gap)
        for row in rows { place(row, width: column, height: row.height(width: column), below: 0) }
        y += ChatLook.turnGap
        let toggle = automatic.intrinsicContentSize, x = toggle.width + ConnectPage.gap, words = max(0, column - x)
        automatic.frame = NSRect(x: inset, y: y, width: toggle.width, height: toggle.height)
        place(automaticTitle, x: x, width: words, height: automaticTitle.wrapped(words), below: ChatLook.pillGap / 2)
        place(explanation, x: x, width: words, height: explanation.wrapped(words), below: ChatLook.turnGap)
        if !tryIt.isHidden { place(tryIt, x: x, width: min(words, tryIt.width), height: ConnectPage.buttonHeight, below: 0) }
        y += ChatLook.topInset
        page.setFrameSize(NSSize(width: width, height: max(scroll.contentView.bounds.height, y)))
    }

    // MARK: Scenarios

    /// `press:<app>` its button, `automatic` the switch, `ask` Try a Question; then what each app's button says, and the fan.
    func debug(_ step: String) -> String {
        if step.hasPrefix("press:"), let id = ConnectedApp.ID(rawValue: String(step.dropFirst(6))) { press(id) }
        if step == "automatic" { automatic.performClick(nil) }
        if step == "ask" { ask() }
        let said = rows.map { "\($0.app.id.rawValue)=\($0.word)" }.joined(separator: "|")
        return "\(said) automatic=\(service.apps.isAutomatic) fan=\(fan.shown.map(\.rawValue).joined(separator: ","))"
    }
}

/// The column, y down.
@MainActor
private final class ConnectColumn: NSView {
    override var isFlipped: Bool { true }
}

private extension NSTextField {
    func wrapped(_ width: CGFloat) -> CGFloat { ceil(sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height) }
}

/// The connected apps' cards, spread like a hand. A newly connected one springs up from under the others, which make room.
@MainActor
final class ConnectFan: NSView {
    private(set) var shown: [ConnectedApp.ID] = []
    private var cards: [ConnectedApp.ID: CALayer] = [:]

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ apps: [ConnectedApp.ID], animated: Bool) {
        guard apps != shown else { return }
        let gone = shown.filter { !apps.contains($0) }, new = apps.filter { !shown.contains($0) }
        shown = apps
        let moves = animated && window != nil && !ReduceMotion.isOn, fades = animated && window != nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for app in new {
            let card = cards[app] ?? make(app)
            cards[app] = card
            card.transform = Self.transform(ConnectPage.away, scale: ConnectPage.awayScale)
            card.opacity = 0
        }
        for (app, card) in cards {
            let place = apps.firstIndex(of: app).map { ConnectPage.fan($0, of: apps.count) }
            let to = place.map { Self.transform($0) } ?? Self.transform(ConnectPage.away, scale: ConnectPage.awayScale), alpha: Float = place == nil ? 0 : 1
            let from = card.presentation() ?? card
            if moves {
                let move = CASpringAnimation(keyPath: "transform", spring: new.contains(app) ? Design.Motion.lively : Design.Motion.settle)
                (move.fromValue, move.toValue) = (new.contains(app) ? card.transform : from.transform, to)
                card.add(move, forKey: "place")
            }
            if fades, new.contains(app) || gone.contains(app) { ChatRow.fade(card, from: new.contains(app) ? 0 : from.opacity, to: alpha) }
            card.transform = to
            card.opacity = alpha
            card.zPosition = CGFloat(-(apps.firstIndex(of: app) ?? 0))
        }
        CATransaction.commit()
    }

    func redraw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (app, card) in cards { card.contents = ConnectIcons.card(app, side: ConnectPage.cardSide) }
        CATransaction.commit()
    }

    private func make(_ app: ConnectedApp.ID) -> CALayer {
        let card = CALayer(), shadow = Design.Shadow.popover, side = ConnectPage.cardSide
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        card.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        card.position = CGPoint(x: bounds.midX, y: bounds.midY)
        card.contentsScale = window?.backingScaleFactor ?? 2
        card.contents = ConnectIcons.card(app, side: side)
        card.shadowColor = NSColor.black.cgColor
        card.shadowOpacity = Float(shadow.opacity) / 2
        card.shadowRadius = shadow.radius / 2
        card.shadowOffset = CGSize(width: 0, height: shadow.y / 2)
        CATransaction.commit()
        layer?.addSublayer(card)
        return card
    }

    /// The view counts y up and turns the other way round from ConnectPage.
    private static func transform(_ card: ConnectPage.Card, scale: CGFloat = 1) -> CATransform3D {
        let turned = CATransform3DRotate(CATransform3DMakeTranslation(card.x, -card.y, 0), -card.turn * .pi / 180, 0, 0, 1)
        return CATransform3DScale(turned, scale, scale, 1)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for card in cards.values { card.position = CGPoint(x: bounds.midX, y: bounds.midY) }
        CATransaction.commit()
    }
}

/// An app: its icon, its name over what Cram can see there, and its button.
@MainActor
final class ConnectRow: NSView {
    let app: ConnectedApp
    var onPress: () -> Void = {} { didSet { button.onPress = onPress } }
    var accent = NSColor.controlAccentColor { didSet { applyColors() } }
    private(set) var word = ""
    private let icon = NSImageView(), name = NSTextField(labelWithString: ""), line = NSTextField(wrappingLabelWithString: "")
    private let button = ConnectButton(), spinner = NSProgressIndicator(), rule = CALayer()
    private var row: ConnectPage.Row?

    init(_ app: ConnectedApp) {
        self.app = app
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(rule)
        name.stringValue = app.name
        name.font = .systemFont(ofSize: ChatLook.body, weight: .semibold)
        line.font = .systemFont(ofSize: ChatLook.small)
        line.textColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.setAccessibilityLabel(ConnectPage.Offer.wait.title)
        [icon, name, line, button, spinner].forEach(addSubview)
        redrawIcon()
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func redrawIcon() { icon.image = ConnectIcons.card(app.id, side: ConnectPage.rowCard) }

    func show(_ row: ConnectPage.Row, animated: Bool) {
        guard row != self.row else { return }
        self.row = row
        (word, line.stringValue) = (row.word, row.line)
        button.isHidden = row.offer == .wait
        if row.offer == .wait { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        drawButton(animated: animated)
        needsLayout = true
    }

    private func drawButton(animated: Bool) {
        guard let row else { return }
        button.setAccessibilityLabel("\(row.word), \(app.name)")
        switch row.offer {
        case .connect: button.show(row.word, .filled(accent), animated: animated)
        case .tryAgain, .signIn: button.show(row.word, .plain, animated: animated)
        case .disconnect: button.show(row.word, .on, under: row.offer.title, animated: animated)
        case .wait: break
        }
    }

    private func applyColors() {
        let ink = Design.Ink.separator(light: !NoteEditorView.dark)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rule.backgroundColor = NSColor(white: ink.white, alpha: ink.alpha).cgColor
        CATransaction.commit()
        drawButton(animated: false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func words(_ width: CGFloat) -> CGFloat {
        max(0, width - ConnectPage.rowCard - 2 * ConnectPage.gap - (button.isHidden ? ConnectPage.buttonHeight : button.width))
    }

    func height(width: CGFloat) -> CGFloat {
        2 * ConnectPage.rowInset + max(ConnectPage.buttonHeight, name.intrinsicContentSize.height + line.wrapped(words(width)))
    }

    override func layout() {
        super.layout()
        let card = ConnectPage.rowCard, tall = ConnectPage.buttonHeight, x = card + ConnectPage.gap, wide = words(bounds.width)
        let head = name.intrinsicContentSize.height, foot = line.wrapped(wide), top = (bounds.height - head - foot) / 2
        icon.frame = NSRect(x: 0, y: (bounds.height - card) / 2, width: card, height: card)
        name.frame = NSRect(x: x, y: top, width: wide, height: head)
        line.frame = NSRect(x: x, y: top + head, width: wide, height: foot)
        button.frame = NSRect(x: bounds.width - button.width, y: (bounds.height - tall) / 2, width: button.width, height: tall)
        let spin = spinner.intrinsicContentSize
        spinner.frame = NSRect(x: bounds.width - tall / 2 - spin.width / 2, y: (bounds.height - spin.height) / 2, width: spin.width, height: spin.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rule.frame = NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        CATransaction.commit()
    }
}

/// A capsule with a word in it. A connected app's is green with a check, and says Disconnect under the pointer.
@MainActor
final class ConnectButton: NSView, PointerHovering {
    enum Look: Equatable { case filled(NSColor), plain, on }

    var onPress: () -> Void = {}
    private let label = NSTextField(labelWithString: ""), check = NSImageView()
    private var look = Look.plain, title = "", under: String?
    private var hovering = false { didSet { if hovering != oldValue { draw(animated: true) } } }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = ConnectPage.buttonHeight / 2
        layer?.cornerCurve = .continuous
        label.font = .systemFont(ofSize: Design.TypeSize.body, weight: .semibold)
        label.alignment = .center
        check.image = SidebarSymbols.image("checkmark", size: Design.TypeSize.caption, weight: .bold)
        check.setAccessibilityElement(false)
        [label, check].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// `under`: what it says under the pointer.
    func show(_ title: String, _ look: Look, under: String? = nil, animated: Bool) {
        guard (title, look, under) != (self.title, self.look, self.under) else { return draw(animated: false) }
        let landed = look == .on && self.look != .on
        (self.title, self.look, self.under) = (title, look, under)
        draw(animated: animated)
        needsLayout = true
        // Connected: a small pop, once.
        guard landed, animated, window != nil, !ReduceMotion.isOn, let layer else { return }
        let small = CATransform3DScale(CATransform3DMakeTranslation(bounds.midX * 0.1, bounds.midY * 0.1, 0), 0.9, 0.9, 1)
        let pop = CASpringAnimation(keyPath: "transform", spring: Design.Motion.lively)
        (pop.fromValue, pop.toValue) = (small, CATransform3DIdentity)
        layer.add(pop, forKey: "pop")
    }

    private var checkWidth: CGFloat { look == .on ? (check.image?.size.width ?? 0) + ChatLook.pillGap / 2 : 0 }

    /// As wide as the wider of its two words, so it stays put under the pointer.
    var width: CGFloat {
        let font = label.font ?? .systemFont(ofSize: Design.TypeSize.body)
        func wide(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: [.font: font]).width) }
        return max(wide(title) + checkWidth, under.map(wide) ?? 0) + 2 * ConnectPage.buttonInset
    }

    private func draw(animated: Bool) {
        let light = !NoteEditorView.dark, fill: NSColor, ink: NSColor, leaves = hovering && under != nil
        switch look {
        case .filled(let accent):
            fill = hovering ? accent.blended(withFraction: ChatLook.groundTint, of: light ? .black : .white) ?? accent : accent
            ink = (HexColor.luminance(Color(nsColor: accent).hexString) ?? 0) > 0.6 ? .black : .white
        case .plain:
            let shade = hovering ? Design.Ink.glyphHover(light: light) : Design.Ink.rowHover(light: light)
            (fill, ink) = (NSColor(white: shade.white, alpha: shade.alpha), .labelColor)
        case .on:
            let shade = Design.Ink.glyphHover(light: light)
            fill = leaves ? NSColor(white: shade.white, alpha: shade.alpha) : NSColor.systemGreen.withAlphaComponent(ConnectPage.onTint)
            // Green words on green paper need to be darker, or lighter in the dark, than the system's green.
            ink = leaves ? .labelColor : NSColor.systemGreen.blended(withFraction: 0.5, of: light ? .black : .white) ?? .labelColor
        }
        SidebarHoverFade.fill(fill.cgColor, on: layer, fade: animated ? .field : nil)
        label.stringValue = leaves ? under ?? title : title
        label.textColor = ink
        check.contentTintColor = ink
        check.isHidden = look != .on || leaves
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height, mark = check.isHidden ? 0 : checkWidth, words = min(ceil(label.intrinsicContentSize.width), bounds.width - mark)
        let x = (bounds.width - mark - words) / 2
        check.frame = NSRect(x: x, y: 0, width: check.image?.size.width ?? 0, height: bounds.height)
        label.frame = NSRect(x: x + mark, y: (bounds.height - height) / 2, width: words, height: height)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    var pointerHovered: Bool { hovering }
    func pointerHoverChecked(_ inside: Bool) { hovering = inside }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress() } }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityHelp() -> String? { under }
    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }
}
