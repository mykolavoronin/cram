import CraCore
import NaturalLanguage
import Translation
import UIKit

/// "Translate from French?" above the bar once a page in another language has loaded (`MobileTranslateOffer`): Translate,
/// a menu with Always and Never for that language, and a close button.
final class TranslateOfferView: UIView {
    private let label = UILabel()
    let translate = UIButton(type: .system)
    let more = MenuButton(type: .system)
    let close = UIButton(type: .system)

    static let height: CGFloat = 48

    /// Knows whether its menu is up, so the offer doesn't leave from under it.
    final class MenuButton: UIButton {
        private(set) var isMenuUp = false

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
                                             animator: UIContextMenuInteractionAnimating?) {
            super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
            isMenuUp = true
        }

        override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
                                             animator: UIContextMenuInteractionAnimating?) {
            super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
            isMenuUp = false
        }
    }

    init(question: String) {
        super.init(frame: .zero)
        accessibilityIdentifier = "translate-offer"
        // The colours of the capsules that say what just happened (`announce`).
        let ink = Palette.dynamic(light: .white, dark: .black)
        backgroundColor = Palette.dynamic(light: Palette.rgb(0x2d2c31), dark: Palette.rgb(0xececee))
        layer.cornerRadius = Self.height / 2
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.2
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)

        label.text = question
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.textColor = ink
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.accessibilityIdentifier = "translate-offer-question"
        addSubview(label)

        var filled = UIButton.Configuration.filled()
        filled.attributedTitle = AttributedString(L10n.tr("Translate"), attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .semibold)]))
        filled.titleLineBreakMode = .byTruncatingTail
        filled.cornerStyle = .capsule
        filled.baseBackgroundColor = Palette.rgb(MobileBlockerNotices.pillBottom)
        filled.baseForegroundColor = .white
        filled.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
        translate.configuration = filled
        translate.accessibilityIdentifier = "translate-offer-translate"
        addSubview(translate)

        for (button, symbol, id, name) in [(more as UIButton, "ellipsis", "translate-offer-more", L10n.tr("More")),
                                           (close, "xmark", "translate-offer-close", L10n.tr("Close"))] {
            button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)), for: .normal)
            button.tintColor = ink
            button.accessibilityIdentifier = id
            button.accessibilityLabel = name
            addSubview(button)
        }
        more.showsMenuAsPrimaryAction = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = bounds.height
        close.frame = CGRect(x: bounds.width - 6 - 36, y: 0, width: 36, height: height)
        more.frame = CGRect(x: close.frame.minX - 36, y: 0, width: 36, height: height)
        let width = min(ceil(translate.intrinsicContentSize.width), 130)
        translate.frame = CGRect(x: more.frame.minX - 4 - width, y: (height - 32) / 2, width: width, height: 32)
        label.frame = CGRect(x: 18, y: 0, width: max(0, translate.frame.minX - 10 - 18), height: height)
    }
}

extension BrowserViewController {
    /// Once for each page that has loaded and is on screen: reads what language it is in and offers to translate it, or
    /// translates it where the reader said always. A page that loaded behind the search sheet or in the background is
    /// looked at when it shows.
    func considerTranslateOffer(_ page: WebPage) {
        guard page === shownPage, !page.consideredTranslation, !page.isLoading, !page.isBrowsing, !page.isTranslated,
              settings.value.offersTranslation, !isSearching, switcher == nil, menuHost == nil,
              // A Browse for Me answer is in the reader's language already.
              let tab = store.tabs.first(where: { $0.id == page.tabID }), MobileBrowseForMe.request(fromTabAddress: tab.url) == nil,
              let address = page.webView.url, Self.canTranslate else { return }
        page.consideredTranslation = true
        page.webView.evaluateJavaScript(MobileTranslateOffer.sampleScript, in: nil, in: .defaultClient) { [weak self, weak page] result in
            guard let self, let page, let sample = (try? result.get()) as? String, page.webView.url == address else { return }
            let answer = MobileTranslateOffer.answer(for: Self.reading(of: sample), target: AnswerLanguage.code, preferred: Locale.preferredLanguages,
                                                     settings: self.settings.value, declined: self.declinedTranslations.contains(Self.site(address)))
            guard answer != .nothing else { return }
            Task { @MainActor [weak self, weak page] in
                let language: String
                switch answer {
                case .nothing: return
                case .offer(let code), .translate(let code): language = code
                }
                guard await Self.translates(from: language), let self, let page, page === self.shownPage, page.webView.url == address,
                      !page.isTranslated, !page.isLoading else { return }
                if case .translate = answer { return self.translate(page) }
                // Something else took the screen, or the place over the bar, in the meantime.
                guard !self.isSearching, self.switcher == nil, self.menuHost == nil, self.blockTip == nil, self.fixPill == nil else {
                    page.consideredTranslation = false
                    return
                }
                self.showTranslateOffer(language: language, for: page, site: Self.site(address))
            }
        }
    }

    /// Capitals stand in for a translation in tests (`-CraFakeTranslate YES`).
    private static var canTranslate: Bool {
        if LaunchOptions.value("CraFakeTranslate") == "YES" { return true }
        if #available(iOS 18.0, *) { return true }
        return false
    }

    private static func translates(from language: String) async -> Bool {
        if LaunchOptions.value("CraFakeTranslate") == "YES" { return true }
        guard #available(iOS 18.0, *) else { return false }
        let status = await LanguageAvailability().status(from: Locale.Language(identifier: language), to: Locale.Language(identifier: AnswerLanguage.code))
        return status != .unsupported
    }

    private static func reading(of sample: String) -> MobileTranslateOffer.Reading? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first else { return nil }
        return .init(language: language.rawValue, confidence: confidence, letters: MobileTranslateOffer.letters(in: sample))
    }

    private static func site(_ address: URL) -> String { address.host.map(MobileSettings.siteKey) ?? address.absoluteString }

    private func showTranslateOffer(language: String, for page: WebPage, site: String) {
        dropTranslateOffer()
        let name = MobileTranslateOffer.name(language)
        let offer = TranslateOfferView(question: MobileTranslateOffer.question(language: name))
        offer.translate.addAction(UIAction { [weak self, weak page] _ in
            self?.dropTranslateOffer()
            if let page { self?.translate(page) }
        }, for: .touchUpInside)
        offer.close.addAction(UIAction { [weak self] _ in
            self?.declinedTranslations.insert(site)
            self?.dropTranslateOffer()
        }, for: .touchUpInside)
        offer.more.menu = UIMenu(children: [
            UIAction(title: MobileTranslateOffer.alwaysLabel(language: name), image: UIImage(systemName: "checkmark.circle")) { [weak self, weak page] _ in
                self?.settings.update { $0.alwaysTranslate(language) }
                self?.dropTranslateOffer()
                if let page { self?.translate(page) }
            },
            UIAction(title: MobileTranslateOffer.neverLabel(language: name), image: UIImage(systemName: "nosign")) { [weak self] _ in
                self?.settings.update { $0.neverTranslate(language) }
                self?.dropTranslateOffer()
            },
        ])
        offer.alpha = 0
        view.insertSubview(offer, aboveSubview: bar)
        translateOffer = offer
        placeTranslateOffer()
        let still = UIAccessibility.isReduceMotionEnabled
        if !still { offer.transform = CGAffineTransform(translationX: 0, y: 16) }
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
            offer.alpha = 1
            offer.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: MobileTranslateOffer.question(language: name))
        leaveLater(offer)
    }

    /// The offer goes on its own after a while, but not from under its open menu, nor while VoiceOver may be on its way to it.
    private func leaveLater(_ offer: TranslateOfferView) {
        DispatchQueue.main.asyncAfter(deadline: .now() + MobileTranslateOffer.showsFor) { [weak self, weak offer] in
            guard let self, let offer, self.translateOffer === offer else { return }
            if offer.more.isMenuUp || UIAccessibility.isVoiceOverRunning { return self.leaveLater(offer) }
            self.dropTranslateOffer()
        }
    }

    func dropTranslateOffer() {
        guard let offer = translateOffer else { return }
        translateOffer = nil
        offer.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.2) { offer.alpha = 0 } completion: { _ in offer.removeFromSuperview() }
    }

    /// Above the bar's top edge, where the capsules that say what just happened go, and with it as it leaves.
    func placeTranslateOffer() {
        guard let offer = translateOffer else { return }
        let across = sideRailFrames?.page ?? view.bounds
        let height = TranslateOfferView.height
        let floor = min(barEdgeY, view.bounds.height - view.safeAreaInsets.bottom)
        offer.bounds = CGRect(x: 0, y: 0, width: min(across.width - 32, 400), height: height)
        offer.center = CGPoint(x: across.midX, y: floor - 12 - height / 2)
    }
}
