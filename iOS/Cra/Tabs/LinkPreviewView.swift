import CraCore
import UIKit
import WebKit

/// The page a held link goes to, at the top of its menu (Arc Search 1.16). It is loaded as the page the link is on loads its
/// own: the same cookies (a private tab's own), the same blockers and the same name to the site. Nothing in it can be
/// touched, play, open a window, start a download or go to another app, and it goes with the menu.
final class LinkPreviewView: UIView, WKNavigationDelegate {
    private let webView: WKWebView
    private let placeholder = UIImageView(image: UIImage(systemName: "globe"))
    /// A tap on the picture opens the link, as in Safari.
    var onTap: () -> Void = {}

    init(url: URL, from page: WebPage) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = page.webView.configuration.websiteDataStore
        configuration.applicationNameForUserAgent = page.webView.configuration.applicationNameForUserAgent
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: .zero)
        clipsToBounds = true
        layer.cornerRadius = MobileLinkMenu.previewCornerRadius
        layer.cornerCurve = .continuous
        backgroundColor = .secondarySystemBackground
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityIdentifier = "link-menu-preview"
        accessibilityLabel = L10n.tr("Page Preview")

        placeholder.tintColor = .tertiaryLabel
        placeholder.preferredSymbolConfiguration = .init(pointSize: 28, weight: .regular)
        placeholder.contentMode = .center
        addSubview(placeholder)
        webView.isUserInteractionEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = self
        webView.alpha = 0
        addSubview(webView)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        let options = page.siteOptions(url.host)
        ContentBlocker.shared.whenReady { [weak self] in
            guard let self else { return }
            ContentBlocker.shared.apply(options, to: self.webView.configuration.userContentController)
            self.webView.load(URLRequest(url: url))
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func tapped() { onTap() }

    override func layoutSubviews() {
        super.layoutSubviews()
        placeholder.frame = bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        // Laid out as wide as a phone and drawn smaller, so it is the page as it will look.
        let scale = bounds.width / MobileLinkMenu.previewPageWidth
        webView.transform = .identity
        webView.bounds = CGRect(x: 0, y: 0, width: MobileLinkMenu.previewPageWidth, height: bounds.height / scale)
        webView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        webView.transform = CGAffineTransform(scaleX: scale, y: scale)
    }

    /// Stops the load: the menu is going.
    func stop() {
        webView.navigationDelegate = nil
        webView.stopLoading()
    }

    private func reveal() {
        accessibilityValue = webView.title
        guard webView.alpha == 0 else { return }
        UIView.animate(withDuration: 0.25) { self.webView.alpha = 1 }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let goes = !navigationAction.shouldPerformDownload && MobileLinkMenu.previewLoads(navigationAction.request.url?.absoluteString ?? "")
        decisionHandler(goes ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let disposition = (navigationResponse.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition") ?? ""
        let shows = navigationResponse.canShowMIMEType && !disposition.lowercased().hasPrefix("attachment")
        decisionHandler(shows ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        // A page that takes long to finish shows what it has by then.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.reveal() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { reveal() }
}
