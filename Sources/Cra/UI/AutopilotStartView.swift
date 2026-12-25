import AppKit

/// The page a new task or a new repeating task is written on (`repeat://new-task`, `repeat://new`), after Dia's: what it is for,
/// and the field at the foot. A repeating task's time is read by the AI tool, and the card shows it before anything is kept.
@MainActor
final class AutopilotStartView: NSView {
    private let repeats: Bool
    private let composer = ChatComposer()
    private let title = NSTextField(labelWithString: ""), detail = NSTextField(wrappingLabelWithString: ""), problem = NSTextField(wrappingLabelWithString: "")
    private var picture: PartIconView?
    private var pills: [ChatPill] = []
    private var card: AutopilotAskCard?
    private var reading: Task<Void, Never>?
    var onAppearanceChange: () -> Void = {}

    /// `repeats`: the page of a new repeating task.
    init(repeats: Bool) {
        self.repeats = repeats
        super.init(frame: .zero)
        wantsLayer = true
        title.stringValue = repeats ? L10n.tr("Have it done again and again") : L10n.tr("Put Autopilot to work")
        detail.stringValue = repeats ? L10n.tr("Say what to do and when. The answer waits in a pinned tab, with a dot when it is new.")
                                     : L10n.tr("Autopilot clicks, types and goes through pages for you. Say what to do and watch it work.")
        let serif = NSFont.systemFont(ofSize: AutopilotStartLook.title, weight: .semibold)
        title.font = serif.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: AutopilotStartLook.title) } ?? serif
        detail.font = .systemFont(ofSize: Design.TypeSize.body)
        detail.textColor = .secondaryLabelColor
        problem.font = .systemFont(ofSize: ChatLook.small)
        problem.textColor = .secondaryLabelColor
        for label in [title, detail, problem] {
            label.alignment = .center
            label.isSelectable = false
            addSubview(label)
        }
        title.lineBreakMode = .byWordWrapping
        title.maximumNumberOfLines = 2
        addSubview(composer)
        composer.menuHelp = repeats ? L10n.tr("More Ways to Repeat") : L10n.tr("Saved Prompts")
        composer.onSend = { [weak self] in self?.send($0) }
        composer.onStop = { [weak self] in self?.stopReading() }
        composer.onHeight = { [weak self] in
            self?.say("")
            self?.needsLayout = true
        }
        composer.makeMenu = { [weak self] in self?.makeMenu() ?? NSMenu() }
        applyColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func focus() { if card == nil { window?.makeFirstResponder(composer.field) } }
    func leave() { reading?.cancel() }

    /// Where the field is on screen: the task flies from there into its chat.
    var fieldOnScreen: NSRect? { window.map { $0.convertToScreen(composer.convert(composer.bounds, to: nil)) } }

    /// For scenarios: writes `text` and sends it, picks The Morning Brief, or answers the card.
    func debugSend(_ text: String) {
        composer.text = text
        composer.submit()
    }
    func debugOfferBrief() { offerBrief() }
    func debugAnswer(_ yes: Bool) { card?.press(yes: yes) }
    var debugLook: String {
        "title=\"\(title.stringValue)\" offers=\(pills.count) card=\(card == nil ? 0 : 1) problem=\(problem.stringValue.isEmpty ? 0 : 1) picture=\(picture == nil ? 0 : 1)"
    }

    private var app: AppDelegate? { NSApp.delegate as? AppDelegate }
    private var main: MainWindowController? { window?.windowController as? MainWindowController }
    private var accent: NSColor {
        main.map { NSColor(hex: $0.focusedSpace.theme.accentSource(systemDark: SystemAppearance.shared.isDark)) } ?? .controlAccentColor
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // A turn later the pane is laid out, and its window's space is known.
        DispatchQueue.main.async { [weak self] in
            guard let self, window != nil else { return }
            refresh()
            layoutSubtreeIfNeeded()
            arrive()
            focus()
        }
    }

    // MARK: What it shows

    private func refresh() {
        composer.show(pages: nil, answering: reading != nil,
                      placeholder: repeats ? L10n.tr("Say what to do, and when…") : L10n.tr("What should Autopilot do?"), accent: accent)
        if picture == nil {
            let made = PartIconView(repeats ? .repeat : .task, frame: NSRect(origin: .zero, size: AutopilotStartLook.picture), accent: accent)
            addSubview(made, positioned: .below, relativeTo: composer)
            picture = made
        }
        if pills.isEmpty {
            pills = offers.map { ChatPill($0.0, action: $0.1) }
            pills.forEach { addSubview($0, positioned: .below, relativeTo: composer) }
        }
        needsLayout = true
    }

    private var offers: [(String, () -> Void)] {
        if repeats {
            let example = L10n.tr("Every Friday at 9, find what’s on this weekend")
            return [(MorningBrief.name, { [weak self] in self?.offerBrief() }), (example, { [weak self] in self?.write(example) })]
        }
        return AutopilotService.shared.library.prompts.suffix(3).map { prompt in (prompt.name, { [weak self] in self?.write(prompt.prompt) }) }
    }

    private func write(_ text: String) {
        composer.text = text
        focus()
    }

    private func say(_ words: String) {
        guard problem.stringValue != words else { return }
        problem.stringValue = words
        needsLayout = true
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu(), typed = composer.text
        if repeats {
            MenuItems.add(menu, L10n.tr("Fill In a Schedule…"), image: NSImage(systemSymbolName: "calendar", accessibilityDescription: nil)) { [weak self] in
                AutopilotWindow.shared.edit(AutopilotScheduleDraft(prompt: typed, space: self?.main?.focusedSpaceID))
            }
        } else {
            for prompt in AutopilotService.shared.library.prompts {
                MenuItems.add(menu, prompt.name) { [weak self] in self?.write(prompt.prompt) }
            }
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            MenuItems.add(menu, L10n.tr("Save Prompt"), enabled: !SavedPrompt.cleanPrompt(typed).isEmpty,
                          image: NSImage(systemSymbolName: "bookmark", accessibilityDescription: nil)) { [weak self] in
                AutopilotService.shared.keep(SavedPrompt(name: "", prompt: typed))
                self?.main?.showToast(L10n.tr("Saved"))
            }
        }
        menu.addItem(.separator())
        MenuItems.add(menu, L10n.tr("Autopilot Tasks"), image: NSImage(systemSymbolName: "list.bullet", accessibilityDescription: nil)) { AutopilotWindow.shared.show() }
        return menu
    }

    // MARK: Sending

    private func send(_ text: String) {
        guard AutopilotService.shared.isReady else {
            app?.showAutopilotSettings()
            return
        }
        guard let main else { return }
        guard repeats else {
            main.startTask(text, from: self)
            return
        }
        let start = main.pageBeside(self)?.url
        reading = Task { [weak self] in
            var said = L10n.tr("Say when too, like “every day at 9”.")
            var schedule: AutopilotSchedule?
            do { schedule = try await AutopilotService.shared.readSchedule(text, startURL: start, space: main.focusedSpaceID) } catch {
                said = L10n.tr("That didn’t work. Try again, or fill in a schedule from the + menu.")
            }
            guard let self, !Task.isCancelled else { return }
            reading = nil
            refresh()
            if let schedule { confirm(schedule) } else { say(said) }
        }
        say("")
        refresh()
    }

    private func stopReading() {
        reading?.cancel()
        reading = nil
        refresh()
    }

    private func offerBrief() {
        guard AutopilotService.shared.isReady else {
            app?.showAutopilotSettings()
            return
        }
        guard let main else { return }
        let favorites = main.store.favoriteTabs(in: main.focusedSpace).compactMap(\.tab).map { $0.savedURL.isEmpty ? $0.url : $0.savedURL }
        guard let brief = AutopilotService.shared.morningBrief(favorites: favorites, space: main.focusedSpaceID) else {
            return say(L10n.tr("The brief reads your Favorites. Add your mail, calendar or news there first."))
        }
        confirm(brief)
    }

    /// The task as Cra understood it, with its time, before it is kept.
    private func confirm(_ schedule: AutopilotSchedule) {
        say("")
        let start = schedule.startURL.map { L10n.tr("Starts on \(AutopilotPolicy.host($0))") }
        let shown = AutopilotAskCard(.init(
            symbol: schedule.template?.symbol ?? RepeatTab.symbol, title: schedule.name,
            detail: [AutopilotWords.timing(schedule.timing), start].compactMap { $0 }.joined(separator: " · "), box: schedule.prompt,
            other: (L10n.tr("Edit"), { [weak self] in
                self?.dismissCard()
                AutopilotWindow.shared.edit(AutopilotScheduleDraft(schedule))
            }),
            no: (L10n.tr("Cancel"), { [weak self] in self?.dismissCard() }),
            yes: (L10n.tr("Start Repeating"), { [weak self] in
                guard let self else { return }
                main?.startRepeating(schedule, from: self)
            })), accent: accent)
        card?.removeFromSuperview()
        card = shown
        addSubview(shown)
        composer.isHidden = true
        needsLayout = true
        layoutSubtreeIfNeeded()
        shown.arrive()
        window?.makeFirstResponder(shown)
    }

    private func dismissCard() {
        card?.removeFromSuperview()
        card = nil
        composer.isHidden = false
        needsLayout = true
        focus()
    }

    // MARK: Layout and movement

    override func layout() {
        super.layout()
        let look = AutopilotStartLook.self
        let inset = ChatLook.inset(width: bounds.width), width = max(0, bounds.width - 2 * inset)
        let height = min(composer.height(width: width), max(0, bounds.height - 2 * ChatLook.fieldBottom))
        composer.frame = NSRect(x: inset, y: bounds.height - ChatLook.fieldBottom - height, width: width, height: height)
        var foot = composer.frame.minY
        if let card {
            let tall = card.height(width: width)
            card.frame = NSRect(x: inset, y: bounds.height - ChatLook.fieldBottom - tall, width: width, height: tall)
            foot = card.frame.minY
        }
        func size(_ field: NSTextField, _ width: CGFloat) -> CGFloat {
            field.stringValue.isEmpty ? 0 : ceil(field.sizeThatFits(NSSize(width: width, height: .greatestFiniteMagnitude)).height)
        }
        let said = size(problem, width)
        problem.frame = NSRect(x: inset, y: foot - look.problemGap - said, width: width, height: said)

        let text = min(look.textWidth, width), titleHeight = size(title, text), detailHeight = size(detail, text)
        let widths = pills.map { min(width, $0.width) }
        // Side by side while they fit, else under each other.
        let row = widths.reduce(0, +) + CGFloat(max(0, pills.count - 1)) * ChatLook.pillGap, inRow = row <= width
        let pillsHeight = pills.isEmpty ? 0 : inRow ? ChatLook.pillHeight : CGFloat(pills.count) * (ChatLook.pillHeight + ChatLook.pillGap) - ChatLook.pillGap
        let total = look.picture.height + look.pictureGap + titleHeight + look.titleGap + detailHeight + (pills.isEmpty ? 0 : look.offersGap + pillsHeight)
        var y = max(ChatLook.topInset, (foot - total) / 2)
        picture?.setFrameOrigin(NSPoint(x: (bounds.width - look.picture.width) / 2, y: y))
        y += look.picture.height + look.pictureGap
        title.frame = NSRect(x: (bounds.width - text) / 2, y: y, width: text, height: titleHeight)
        y += titleHeight + look.titleGap
        detail.frame = NSRect(x: (bounds.width - text) / 2, y: y, width: text, height: detailHeight)
        y += detailHeight + look.offersGap
        var x = (bounds.width - row) / 2
        for (pill, w) in zip(pills, widths) {
            pill.frame = NSRect(x: inRow ? x : (bounds.width - w) / 2, y: y, width: w, height: ChatLook.pillHeight)
            if inRow { x += w + ChatLook.pillGap } else { y += ChatLook.pillHeight + ChatLook.pillGap }
        }
        // A low window keeps the field; what doesn't fit over it goes.
        for view in [picture, title, detail] + pills as [NSView?] { view.map { $0.isHidden = $0.frame.maxY > foot } }
    }

    /// The drawing comes first and moves once, the words follow it up.
    private func arrive() {
        for (n, view) in ([[picture], [title], [detail] + pills] as [[NSView?]]).enumerated() {
            for layer in view.compactMap({ $0?.layer }) {
                let start = layer.convertTime(CACurrentMediaTime(), from: nil) + Double(n) * AutopilotStartLook.stagger
                func add(_ animation: CABasicAnimation, _ from: Double, _ to: Double) {
                    animation.fromValue = from
                    animation.toValue = to
                    animation.beginTime = start
                    animation.fillMode = .backwards
                    layer.add(animation, forKey: animation.keyPath)
                }
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.duration = Design.Motion.sidebarSlide
                add(fade, 0, 1)
                if !ReduceMotion.isOn { add(CASpringAnimation(keyPath: "transform.translation.y", spring: Design.Motion.settle), Double(ChatLook.rise), 0) }
            }
        }
        picture?.play()
    }

    private func applyColors() { layer?.backgroundColor = NSColor(hex: NoteEditorView.paper).cgColor }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
        onAppearanceChange()
    }
}
