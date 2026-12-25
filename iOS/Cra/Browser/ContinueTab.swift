import CraCore
import UIKit

/// "Continue from your Mac?" (`LastTab`, `ContinueTabQuestion` in CraCore; not in Arc Search): the page left on the Mac or
/// another device a moment ago, offered in a card at the top of the screen, over the search sheet too, as Cra opens on it.
/// The card's Open, or a tap anywhere on it, opens the page; ✕ or a swipe up puts it away, and it goes by itself.
final class ContinueTabCard: UIView {
    private let symbol = UIImageView()
    private let question = UILabel()
    private let title = UILabel()
    let open = UIButton(type: .system)
    let close = UIButton(type: .system)

    static let height: CGFloat = 64

    init(_ tab: LastTab) {
        super.init(frame: .zero)
        accessibilityIdentifier = "continue-card"
        backgroundColor = Palette.rgb(0x222125, alpha: 0.97)
        layer.cornerRadius = 20
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 16
        layer.shadowOffset = CGSize(width: 0, height: 6)
        let name = switch tab.device {
        case .mac: "laptopcomputer"
        case .phone: "iphone"
        case .pad: "ipad"
        }
        symbol.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .medium))
        symbol.tintColor = .white
        symbol.contentMode = .center
        question.text = tab.question
        question.font = .systemFont(ofSize: 16, weight: .semibold)
        question.textColor = .white
        question.adjustsFontSizeToFitWidth = true
        question.minimumScaleFactor = 0.7
        question.accessibilityIdentifier = "continue-question"
        title.text = tab.title
        title.font = .systemFont(ofSize: 13)
        title.textColor = UIColor(white: 1, alpha: 0.6)
        title.accessibilityIdentifier = "continue-title"
        open.setTitle(L10n.tr("Open"), for: .normal)
        open.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        open.setTitleColor(.black, for: .normal)
        open.backgroundColor = .white
        open.layer.cornerRadius = 16
        open.accessibilityIdentifier = "continue-open"
        close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .medium)), for: .normal)
        close.tintColor = UIColor(white: 1, alpha: 0.6)
        close.accessibilityIdentifier = "continue-close"
        close.accessibilityLabel = L10n.tr("Close")
        for view in [symbol, question, title, open, close] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        symbol.frame = CGRect(x: 14, y: 0, width: 30, height: bounds.height)
        close.frame = CGRect(x: bounds.width - 44, y: (bounds.height - 44) / 2, width: 40, height: 44)
        let width = max(60, open.intrinsicContentSize.width + 28)
        open.frame = CGRect(x: close.frame.minX - width, y: (bounds.height - 32) / 2, width: width, height: 32)
        let text = CGRect(x: 54, y: 0, width: max(0, open.frame.minX - 10 - 54), height: bounds.height)
        question.frame = CGRect(x: text.minX, y: 12, width: text.width, height: 21)
        title.frame = CGRect(x: text.minX, y: 34, width: text.width, height: 18)
    }
}

/// The browser's side of it: what this device leaves for the others, and when it looks for theirs.
final class ContinueTabs {
    var question = ContinueTabQuestion()
    var card: ContinueTabCard?
    /// Counts the times Cra came forward, so a look from before is dropped.
    var visit = 0
    var reading = false
    var saveSoon: DispatchWorkItem?
    var saved: (url: String, title: String, at: Date)?
    var wasOn: Bool?
}

extension BrowserViewController {
    private static var kind: LastTab.Device { UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone }

    // MARK: This device's page

    /// Another page is in front, or its title came. Written once it has stayed a moment.
    func pageChangedForContinuing() {
        continuing.saveSoon?.cancel()
        let save = DispatchWorkItem { [weak self] in self?.saveLastTab() }
        continuing.saveSoon = save
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: save)
    }

    private func saveLastTab() {
        continuing.saveSoon?.cancel()
        guard settings.value.asksToContinue, let page = shownPage, let url = page.webView.url?.absoluteString else { return }
        let incognito = store.tabs.first { $0.id == page.tabID }?.isIncognito ?? true
        let now = Date(), title = page.webView.title ?? ""
        if let saved = continuing.saved, saved.url == url, saved.title == title, now.timeIntervalSince(saved.at) < 10 { return }
        guard let tab = LastTab(address: url, title: title, device: Self.kind, offTheRecord: incognito, usedAt: now) else { return }
        continuing.saved = (url, title, now)
        LastTabFiles.save(tab)
    }

    /// Cra is left: the page's time is now.
    func leftForContinuing() {
        continuing.visit += 1
        continuing.question.left(at: Date())
        saveLastTab()
    }

    /// App Settings ▸ Continue from Other Devices: off, this device's file holds no page any more.
    func continuingSettingChanged() {
        let on = settings.value.asksToContinue
        defer { continuing.wasOn = on }
        guard let was = continuing.wasOn, was != on else { return }
        continuing.saved = nil
        if on { return saveLastTab() }
        continuing.saveSoon?.cancel()
        dropContinueCard()
        LastTabFiles.save(.nothing(device: Self.kind, at: Date()))
    }

    // MARK: The others' pages

    /// Cra came forward: the other devices' files are looked at now and a few times more, as one may still be on its way.
    func cameBackForContinuing() {
        if continuing.wasOn == nil { continuing.wasOn = settings.value.asksToContinue }
        continuing.visit += 1
        let visit = continuing.visit
        for delay in ContinueTabQuestion.looks {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.lookForLastTabs(visit: visit) }
        }
    }

    private func lookForLastTabs(visit: Int) {
        guard visit == continuing.visit, settings.value.asksToContinue, !continuing.reading, continuing.card == nil else { return }
        continuing.reading = true
        LastTabFiles.others { [weak self] tabs in
            guard let self else { return }
            continuing.reading = false
            guard visit == continuing.visit, canAskToContinue else { return }
            let showing = shownPage?.webView.url?.absoluteString ?? store.selected?.url
            if let tab = continuing.question.ask(tabs, showing: showing, now: Date()) { showContinueCard(tab) }
        }
    }

    /// Never over a sheet or onboarding, nor on an incognito tab or search.
    private var canAskToContinue: Bool {
        settings.value.asksToContinue && continuing.card == nil && presentedViewController == nil && menuHost == nil
            && !(isSearching && incognitoSearch) && !(shownPage != nil && store.selected?.isIncognito == true)
    }

    private func showContinueCard(_ tab: LastTab) {
        let card = ContinueTabCard(tab)
        let open = UIAction { [weak self] _ in self?.openContinued(tab) }
        card.open.addAction(open, for: .touchUpInside)
        card.close.addAction(UIAction { [weak self] _ in self?.dropContinueCard() }, for: .touchUpInside)
        card.addGestureRecognizer(ContinueTap { [weak self] in self?.openContinued(tab) })
        let up = UISwipeGestureRecognizer(target: self, action: #selector(swipedContinueCard))
        up.direction = .up
        card.addGestureRecognizer(up)
        view.addSubview(card)
        continuing.card = card
        placeContinueCard()
        card.alpha = 0
        card.transform = CGAffineTransform(translationX: 0, y: -(ContinueTabCard.height + 8))
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: .allowUserInteraction) {
            card.alpha = 1
            card.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: tab.sentence)
        DispatchQueue.main.asyncAfter(deadline: .now() + ContinueTabQuestion.staysUp) { [weak self, weak card] in
            guard let self, let card, continuing.card === card, !UIAccessibility.isVoiceOverRunning else { return }
            dropContinueCard()
        }
    }

    @objc private func swipedContinueCard() { dropContinueCard() }

    /// Under the status bar, 12 pt in from the sides, no wider than a phone on iPad.
    func placeContinueCard() {
        guard let card = continuing.card else { return }
        let width = min(view.bounds.width - 24, 420)
        card.bounds = CGRect(x: 0, y: 0, width: width, height: ContinueTabCard.height)
        card.center = CGPoint(x: view.bounds.midX, y: view.safeAreaInsets.top + 6 + ContinueTabCard.height / 2)
    }

    func dropContinueCard() {
        guard let card = continuing.card else { return }
        continuing.card = nil
        UIView.animate(withDuration: 0.2) {
            card.alpha = 0
            card.transform = CGAffineTransform(translationX: 0, y: -20)
        } completion: { _ in card.removeFromSuperview() }
    }

    /// The page's own tab when it is open here already, else a new one.
    private func openContinued(_ tab: LastTab) {
        guard continuing.card != nil else { return }
        dropContinueCard()
        incognitoSearch = false
        guard let there = store.tabs.last(where: { $0.url == tab.url && !$0.isIncognito }) else { return open(tab.url) }
        captureSnapshot()
        store.bringToFront(there.id)
        guard let selected = store.selected else { return }
        show(selected)
        leaveSwitcherForPage()
        setSearching(false)
        refreshTabStack()
    }
}

/// A tap anywhere on the card but its buttons.
private final class ContinueTap: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    private let run: () -> Void

    init(_ run: @escaping () -> Void) {
        self.run = run
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(tapped))
        delegate = self
    }

    @objc private func tapped() { run() }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { !(touch.view is UIControl) }
}
