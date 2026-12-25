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
        guard store.settings.passwordsKey, passwordsKeyRole(in: browser) != .none, let page = EmbeddedPages.renderView(in: browser.containerView), let window = page.window,
              let frame = spot.frame(side: ApplePasswords.keySide, in: page.bounds.size, scale: window.backingScaleFactor,
                                     flipped: page.isFlipped) else { return }
        let key = PasswordsKeyView { [weak self, weak browser] in
            guard let self else { return }
            if let browser, passwordsKeyRole(in: browser) == .offersExtension {
                offerApplePasswordsExtension(over: window)
            } else {
                fillFromApplePasswords()
            }
        }
        key.frame = frame
        page.addSubview(key)
    }

    private static func passwordsKey(in browser: CraBrowser) -> PasswordsKeyView? {
        EmbeddedPages.renderView(in: browser.containerView)?.subviews.lazy.compactMap { $0 as? PasswordsKeyView }.first
    }

    private static func removePasswordsKey(from browser: CraBrowser) { passwordsKey(in: browser)?.removeFromSuperview() }

    // MARK: Apple's extension, in a build signed with Apple's browser entitlement

    /// A scenario's stand-in for Apple's extension, by ID. The key then behaves as in a build with the entitlement; the
    /// helper's manifest still goes by the signature (NativeMessagingHosts).
    private static let standInExtension = ProcessInfo.processInfo.environment["CRA_TEST_APPLE_PASSWORDS_EXTENSION"]
    private static let passwordsExtensionID = standInExtension ?? ApplePasswords.extensionID
    private static let reachesExtension = standInExtension != nil || PasskeyAccessService.hasEntitlement

    private static let declinedKey = "applePasswordsExtensionDeclined"
    /// A scenario's Not Now lasts for its run, so the next run is asked again.
    private static var standInDeclined = false
    private static var extensionDeclined: Bool {
        get { standInExtension == nil ? UserDefaults.standard.bool(forKey: declinedKey) : standInDeclined }
        set { if standInExtension == nil { UserDefaults.standard.set(newValue, forKey: declinedKey) } else { standInDeclined = newValue } }
    }

    private func passwordsKeyRole(in browser: CraBrowser) -> ApplePasswords.KeyRole {
        let profile = browser.profilePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Default"
        let entry = Self.reachesExtension ? ExtensionStore.shared.entries.first { $0.extensionID == Self.passwordsExtensionID } : nil
        return ApplePasswords.keyRole(hasEntitlement: Self.reachesExtension, installed: entry?.isInstalled(inProfile: profile) ?? false,
                                      isOn: entry?.isEnabled(inProfile: profile, incognito: browser.isIncognito) ?? false,
                                      canOffer: main?.currentBrowser === browser && !browser.isIncognito, declined: Self.extensionDeclined)
    }

    /// Offers Apple's extension and opens its Web Store page, where the person adds it, and then its setup page.
    private func offerApplePasswordsExtension(over window: NSWindow) {
        guard let main, window.attachedSheet == nil else { return }
        CraLog.note("apple passwords: extension offered")
        let dialog = AppDialog(title: L10n.tr("Show your Apple Passwords at the field?"),
                               message: L10n.tr("Apple’s iCloud Passwords extension lists your logins for each site. Add it from the Chrome Web Store, then type the code your Mac shows."),
                               actions: [DialogAction(L10n.tr("Get Extension")), DialogAction(L10n.tr("Not Now"), role: .cancel)], icon: .passwordKey)
        dialog.present(over: window) { [weak self, weak main] response in
            guard response == .alertFirstButtonReturn, let self, let main else {
                Self.extensionDeclined = true
                CraLog.note("apple passwords: extension declined")
                return
            }
            setUpApplePasswordsExtension(once: main.profileDirectoryName, in: main)
            CraLog.note("apple passwords: store page opened")
            main.openTab(ExtensionActionMenu.webStorePage(id: Self.passwordsExtensionID))
        }
    }

    /// Opens the extension's setup page the first time it is on in `profile`, in this run.
    private func setUpApplePasswordsExtension(once profile: String, in main: MainWindowController) {
        guard Self.awaitedProfiles.insert(profile).inserted else { return }
        observeChanges(for: main, of: { _ in
            ExtensionStore.shared.entries.contains { $0.extensionID == Self.passwordsExtensionID && $0.isEnabled(inProfile: profile) }
        }) { main, isOn in
            guard isOn, Self.awaitedProfiles.remove(profile) != nil else { return }
            CraLog.note("apple passwords: setup page opened in \(profile)")
            main.openTab(ApplePasswords.extensionSetupPage(id: Self.passwordsExtensionID))
        }
    }

    /// The profiles whose extension the person went to the store for.
    private static var awaitedProfiles: Set<String> = []

    // MARK: macOS's Passwords panel

    /// macOS's Edit ▸ AutoFill ▸ Passwords…, which it adds to the Edit menu itself.
    private static func passwordsRow() -> NSMenuItem? {
        for top in NSApp.mainMenu?.items ?? [] {
            guard let menu = top.submenu?.items.first(where: { $0.identifier?.rawValue == ApplePasswords.autoFillMenuID })?.submenu,
                  let row = menu.items.first(where: { $0.identifier?.rawValue == ApplePasswords.passwordsItemID }) else { continue }
            return row
        }
        return nil
    }

    /// The kind of field with the keys in Chromium's page view, as macOS reads it there (`textInputType`: 0 for none, 2 for
    /// a password); nil when another view has the keys.
    private static func pageFieldType(in window: NSWindow?) -> Int? {
        let selector = NSSelectorFromString("textInputType")
        guard let page = window?.firstResponder as? NSView, NSStringFromClass(type(of: page)) == "RenderWidgetHostViewCocoa",
              let method = class_getInstanceMethod(type(of: page), selector) else { return nil }
        typealias Read = @convention(c) (AnyObject, Selector) -> Int32
        return Int(unsafeBitCast(method_getImplementation(method), to: Read.self)(page, selector))
    }

    private static var fieldHasKeys: Bool {
        guard NSApp.isActive, let window = NSApp.keyWindow else { return false }
        return pageFieldType(in: window).map { $0 != 0 } ?? (window.firstResponder is NSText)
    }

    /// Opens the panel for the field with the keys. From the command bar the page takes them back a moment later, so the
    /// field gets half a second to have them. The row's own action goes where the row sends it: its enabled state says
    /// nothing here, as AppKit finds a page's field for it only while the menu is open (macOS 27.3).
    func fillFromApplePasswords(tries: Int = 10) {
        guard let row = Self.passwordsRow(), let action = row.action else {
            CraLog.note("apple passwords: macOS has no AutoFill row")
            applePasswordsToast(L10n.tr("This macOS can’t fill from Passwords here"))
            return
        }
        if Self.fieldHasKeys {
            let taken = NSApp.sendAction(action, to: row.target, from: row)
            CraLog.note("apple passwords: panel asked, taken=\(taken ? 1 : 0)")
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

    // MARK: cra://debug?passwordsKeyPress=<label>

    /// Presses the key where it offers Apple's extension, and only there: elsewhere a press opens macOS's panel, which
    /// takes the screen and shows real logins.
    func debugPressPasswordsKey(_ label: String) {
        guard let browser = main?.currentBrowser, let key = Self.passwordsKey(in: browser) else {
            CraLog.note("passwords key press \(label): no key")
            return
        }
        let role = passwordsKeyRole(in: browser)
        CraLog.note("passwords key press \(label): \(role)")
        if role == .offersExtension { _ = key.accessibilityPerformPress() }
    }

    // MARK: cra://debug?passwordsKey=<label>

    /// Where the key is against the focused field, whether macOS has its Passwords… row, the kind of field macOS finds
    /// in the page, and whether the page still has the keys. Never opens the panel, which would take the screen.
    func debugPasswordsKey(_ label: String) {
        guard let browser = main?.currentBrowser, let page = EmbeddedPages.renderView(in: browser.containerView), let window = page.window else {
            CraLog.note("passwords key \(label): no page")
            return
        }
        let key = Self.passwordsKey(in: browser)
        let row = Self.passwordsRow()?.action == nil ? 0 : 1
        let type = Self.pageFieldType(in: window).map(String.init) ?? "none"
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
                CraLog.note("passwords key \(label): shown=\(key == nil ? 0 : 1) in-field=\(inField) row=\(row) field-type=\(type) page-has-keys=\(window.firstResponder === page ? 1 : 0)")
            }
        }
    }
}
