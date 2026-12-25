import AppKit
import CraEngine
import Vision

/// Apple's Passwords app in Cra (CraCore ApplePasswords): the key in sign-in fields, Fill from Apple Passwords…, Open
/// Apple Passwords, and handing a page's two-factor QR code to it.
extension AppDelegate {
    // MARK: The key in a sign-in field

    /// Follows the page's sign-in fields until its document goes. Safari's engine has macOS's own AutoFill in its fields.
    func watchSignInFields(in browser: CraBrowser, last: String = "") {
        guard !(browser is WebKitBrowser) else { return }
        let params = BrowserManager.jsonObjectString(["expression": SignInField.watch(last: last), "returnByValue": true, "awaitPromise": true])
        browser.evaluate(inIsolatedWorld: PageScript.world, params: params) { [weak self, weak browser] result, _ in
            DispatchQueue.main.async {
                guard let self, let browser else { return }
                let answer = BrowserManager.stringResult(result)
                let change = SignInField.Change(answer: answer)
                switch change {
                case .ended: return
                case .hide: Self.removePasswordsKey(from: browser)
                case .show(let spot): self.showPasswordsKey(at: spot, in: browser)
                }
                self.watchSignInFields(in: browser, last: answer ?? "")
            }
        }
    }

    private func showPasswordsKey(at spot: SignInField.Spot, in browser: CraBrowser) {
        Self.removePasswordsKey(from: browser)
        guard store.settings.passwordsKey, let page = EmbeddedPages.renderView(in: browser.containerView), let window = page.window,
              let frame = spot.frame(side: ApplePasswords.keySide, in: page.bounds.size, scale: window.backingScaleFactor,
                                     flipped: page.isFlipped) else { return }
        let key = PasswordsKeyView { [weak self] in self?.fillFromApplePasswords() }
        key.frame = frame
        page.addSubview(key)
    }

    private static func passwordsKey(in browser: CraBrowser) -> PasswordsKeyView? {
        EmbeddedPages.renderView(in: browser.containerView)?.subviews.lazy.compactMap { $0 as? PasswordsKeyView }.first
    }

    private static func removePasswordsKey(from browser: CraBrowser) { passwordsKey(in: browser)?.removeFromSuperview() }

    // MARK: macOS's Passwords panel

    /// macOS's Edit ▸ AutoFill ▸ Passwords…, which it adds to the Edit menu itself.
    private static func passwordsRow() -> (menu: NSMenu, index: Int)? {
        for top in NSApp.mainMenu?.items ?? [] {
            guard let menu = top.submenu?.items.first(where: { $0.identifier?.rawValue == ApplePasswords.autoFillMenuID })?.submenu,
                  let i = menu.items.firstIndex(where: { $0.identifier?.rawValue == ApplePasswords.passwordsItemID }) else { continue }
            menu.update()
            return (menu, i)
        }
        return nil
    }

    /// Opens the panel for the field with the keys. From the command bar the page takes them back a moment later, so the
    /// row gets half a second to come on.
    func fillFromApplePasswords(tries: Int = 10) {
        guard let (menu, i) = Self.passwordsRow() else {
            CraLog.note("apple passwords: macOS has no AutoFill row")
            applePasswordsToast(L10n.tr("This macOS can’t fill from Passwords here"))
            return
        }
        if menu.items[i].isEnabled {
            CraLog.note("apple passwords: panel asked")
            menu.performActionForItem(at: i)
        } else if tries > 0 {
            composition.clock.after(0.05) { [weak self] in self?.fillFromApplePasswords(tries: tries - 1) }
        } else {
            CraLog.note("apple passwords: no field")
            applePasswordsToast(L10n.tr("Click a sign-in field first"))
        }
    }

    private func applePasswordsToast(_ text: String) {
        if let little = keyLittleWindow { little.showToast(text) } else { main?.showToast(text) }
    }

    /// Apple's Passwords app, or the Mac's password settings where there is none (before macOS 15).
    func openApplePasswords() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: ApplePasswords.appID) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(PasskeyAccessService.autoFillSettings)
        }
    }

    // MARK: Two-factor setup

    /// Reads the QR code the page shows, on the Mac, and offers its two-factor setup to the Mac's passwords app. Only on
    /// the person's own command: Cra never looks for one by itself.
    func setUpVerificationCode() {
        let little = keyLittleWindow
        guard let browser = little?.browser ?? main?.currentBrowser, let window = little?.window ?? main?.window else { return }
        let navigation = browser.navigationStarts
        browser.captureScreenshot(params: #"{"format":"png","captureBeyondViewport":false}"#) { [weak self, weak browser] shot, _ in
            DispatchQueue.global(qos: .userInitiated).async {
                let setup = VerificationCodeSetup.only(in: Self.qrCodes(in: shot))
                DispatchQueue.main.async {
                    guard let self, let browser, browser.navigationStarts == navigation, window.attachedSheet == nil else { return }
                    CraLog.note("two-factor setup: \(setup == nil ? "no code on the page" : "found")")
                    guard let setup else {
                        self.applePasswordsToast(L10n.tr("No two-factor QR code on this page"))
                        return
                    }
                    self.offer(setup, over: window)
                }
            }
        }
    }

    private func offer(_ setup: VerificationCodeSetup, over window: NSWindow) {
        let title = setup.name.isEmpty ? L10n.tr("Set up a verification code?") : L10n.tr("Set up a verification code for \(setup.name)?")
        let dialog = AppDialog(title: title, message: L10n.tr("Your passwords app then fills the codes this site asks for."),
                               actions: [DialogAction(L10n.tr("Set Up")), .cancel], icon: .passwordKey)
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            NSWorkspace.shared.open(setup.url)
        }
    }

    nonisolated private static func qrCodes(in shot: String?) -> [String] {
        guard let shot, let reply = try? JSONSerialization.jsonObject(with: Data(shot.utf8)) as? [String: Any],
              let data = (reply["data"] as? String).flatMap({ Data(base64Encoded: $0) }) else { return [] }
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try? VNImageRequestHandler(data: data).perform([request])
        return (request.results ?? []).compactMap(\.payloadStringValue)
    }

    // MARK: cra://debug?passwordsKey=<label>

    /// Where the key is against the focused field, whether macOS's row could open its panel for it, and whether the
    /// page still has the keys. Never opens the panel, which would take the screen.
    func debugPasswordsKey(_ label: String) {
        guard let browser = main?.currentBrowser, let page = EmbeddedPages.renderView(in: browser.containerView), let window = page.window else {
            CraLog.note("passwords key \(label): no page")
            return
        }
        let key = Self.passwordsKey(in: browser)
        let row = Self.passwordsRow().map { $0.menu.items[$0.index].isEnabled ? "on" : "off" } ?? "none"
        let js = "(r => [r.left, r.top, r.right, r.bottom, devicePixelRatio].join(','))(document.activeElement.getBoundingClientRect())"
        browser.evaluate(inIsolatedWorld: PageScript.world, params: BrowserManager.jsonObjectString(["expression": js, "returnByValue": true])) { result, _ in
            DispatchQueue.main.async {
                let v = BrowserManager.stringResult(result)?.split(separator: ",").compactMap { Double($0) } ?? []
                var inField = "no"
                if let key, v.count == 5 {
                    let zoom = v[4] / window.backingScaleFactor
                    let top = page.isFlipped ? key.frame.minY : page.bounds.height - key.frame.maxY
                    let field = CGRect(x: v[0] * zoom, y: v[1] * zoom, width: (v[2] - v[0]) * zoom, height: (v[3] - v[1]) * zoom)
                    inField = field.insetBy(dx: -1, dy: -1).contains(CGRect(x: key.frame.minX, y: top, width: key.frame.width, height: key.frame.height)) ? "yes" : "no"
                }
                CraLog.note("passwords key \(label): shown=\(key == nil ? 0 : 1) in-field=\(inField) row=\(row) page-has-keys=\(window.firstResponder === page ? 1 : 0)")
            }
        }
    }
}
