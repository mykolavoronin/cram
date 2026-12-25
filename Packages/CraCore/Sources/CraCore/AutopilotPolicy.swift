import Foundation

/// Which of Autopilot's steps Cram takes by itself, which it puts to the person, and which it never takes. The rule is the
/// other way round from a block list: a step is free only when Cram recognizes it as one that sends, buys, posts and deletes
/// nothing, and everything else is asked about. The model's own word for a step can add a question, not remove one, because
/// the page the model reads may be trying to steer it.
public struct AutopilotPolicy: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case sends, buys, posts, deletes, changesAccount
        /// A form other than a search.
        case submits
        /// A control Cram can't tell the effect of.
        case unknownControl
        /// Text with line breaks: in many chats each one sends.
        case lineBreaks
        /// The first text typed into a site the task doesn't name.
        case types(host: String)
        /// An address the model wrote, on a site the task doesn't name: the address itself could carry something it read.
        case opens(url: String)
        case downloads
        /// A mail, phone or other app's link.
        case opensApp
        /// The page's own question (confirm, prompt, leave page).
        case dialog(String)
    }

    public enum Refusal: Equatable, Sendable {
        case secretField, uploads, notAWebPage, localNetwork, missing, unknownKey, denied, notAField
    }

    public enum Decision: Equatable, Sendable {
        case free
        case ask(Reason)
        case refuse(Refusal)
        /// The person signs in themselves, then the run goes on.
        case signIn
    }

    /// Sites the person chose: the page the run started on and those the task names.
    public let trustedSites: Set<String>
    /// The run may work with this Mac's or the network's own pages only when it started on one.
    public let allowsLocal: Bool
    private var typedSites: Set<String> = []
    private var controlSites: Set<String> = []
    private var denied: Set<String> = []

    public init(task: String, startURL: String?) {
        var sites = Set(Self.addresses(in: task).compactMap { SiteKey.site(of: $0) })
        if let site = startURL.flatMap(SiteKey.site(of:)) { sites.insert(site) }
        trustedSites = sites
        allowsLocal = startURL.map { Self.isWeb($0) && !Self.isPublic($0) } ?? false
    }

    // MARK: Decisions

    /// `target` is nil for a step without an element; for a click, fill or choose that means Cram couldn't read it.
    public func decide(_ action: AutopilotAction, target: AutopilotTarget?, pageURL: String) -> Decision {
        let decision = step(action, target: target, pageURL: pageURL)
        if case .ask(let reason) = decision {
            if denied.contains(Self.denialKey(action, target: target, pageURL: pageURL)) { return .refuse(.denied) }
            // The model may know better what an unknown control does.
            if reason == .unknownControl || reason == .submits, let named = Self.reason(action.effect) { return .ask(named) }
            return decision
        }
        if decision == .free, [.open, .click, .choose, .press].contains(action.kind), let named = Self.reason(action.effect) {
            return denied.contains(Self.denialKey(action, target: target, pageURL: pageURL)) ? .refuse(.denied) : .ask(named)
        }
        return decision
    }

    /// Whether the run may stay on the page it reached. A public site must not lead it onto the local network.
    public func pageRefusal(_ url: String) -> Refusal? {
        guard Self.isWeb(url) else { return .notAWebPage }
        return !allowsLocal && !Self.isPublic(url) ? .localNetwork : nil
    }

    private func step(_ action: AutopilotAction, target: AutopilotTarget?, pageURL: String) -> Decision {
        switch action.kind {
        case .scroll, .back, .wait, .ask, .done, .fail: return .free
        case .open: return open(action.text ?? "")
        case .click: return target.map { click($0, pageURL: pageURL) } ?? .ask(.unknownControl)
        case .fill: return target.map { fill($0, text: action.text ?? "", pageURL: pageURL) } ?? .refuse(.notAField)
        case .choose:
            guard let target, target.tag == "select" else { return .refuse(.notAField) }
            return needsPerson(target, pageURL: pageURL) ? .signIn : Self.risk(target.name).map { .ask($0) } ?? .free
        case .press:
            guard let key = action.key else { return .refuse(.unknownKey) }
            guard key == .enter else { return .free }
            guard let target else { return .ask(.unknownControl) }
            guard target.isEditable else { return click(target, pageURL: pageURL) }
            if Self.isSecret(target) { return .refuse(.secretField) }
            if needsPerson(target, pageURL: pageURL) { return .signIn }
            if target.form?.isSearch == true { return mayType(on: pageURL) ? .free : .ask(.types(host: Self.host(pageURL))) }
            return .ask(target.form == nil ? .sends : .submits)
        }
    }

    private func open(_ text: String) -> Decision {
        let url = Self.address(text)
        guard Self.isWeb(url), let site = SiteKey.site(of: url), let parts = URLComponents(string: url), parts.user == nil, parts.password == nil else {
            return .refuse(.notAWebPage)
        }
        if !allowsLocal, !Self.isPublic(url) { return .refuse(.localNetwork) }
        if let risk = Self.pathRisk(url) { return .ask(risk) }
        if trustedSites.contains(site) || Self.isSearchEngine(parts) { return .free }
        // A site's front page: nothing in the address but its name.
        let host = parts.host?.lowercased() ?? ""
        if host == site || host == "www." + site, ["", "/"].contains(parts.path), parts.query == nil, parts.fragment == nil, parts.port == nil { return .free }
        return .ask(.opens(url: AutopilotText.line(url, limit: 300)))
    }

    private func click(_ target: AutopilotTarget, pageURL: String) -> Decision {
        if target.type == "file" { return .refuse(.uploads) }
        if Self.isSecret(target) { return .refuse(.secretField) }
        if let href = target.href, !Self.staysOnPage(href, pageURL: pageURL) {
            guard Self.isWeb(href) else { return .ask(href.lowercased().hasPrefix("javascript:") ? .unknownControl : .opensApp) }
            if !allowsLocal, !Self.isPublic(href) { return .refuse(.localNetwork) }
            if target.downloads { return .ask(.downloads) }
            // A long name is a headline ("How to remove a stain"), not a command.
            let command = Self.words(target.name).count <= 4 && target.name.count <= 40
            return ((command ? Self.risk(target.name) : nil) ?? Self.pathRisk(href)).map { .ask($0) } ?? .free
        }
        if needsPerson(target, pageURL: pageURL) { return .signIn }
        if target.isEditable { return .free }
        if let risk = Self.risk(target.name) { return .ask(risk) }
        let submits = target.form != nil && ["submit", "image"].contains(target.type)
        if submits {
            guard target.form?.isSearch == true else { return .ask(.submits) }
            return mayType(on: pageURL) ? .free : .ask(.types(host: Self.host(pageURL)))
        }
        let harmlessKind = ["tab", "option", "combobox", "searchbox", "textbox"].contains(target.role) || ["select", "option", "summary"].contains(target.tag)
            // Ticked in a form, it does nothing until the form is sent.
            || target.form != nil && ["checkbox", "radio"].contains(target.type) && target.role != "switch"
        if harmlessKind || target.expands || Self.isHarmless(target.name) || controlSites.contains(Self.site(pageURL)) { return .free }
        return .ask(.unknownControl)
    }

    private func fill(_ target: AutopilotTarget, text: String, pageURL: String) -> Decision {
        if target.type == "file" { return .refuse(.uploads) }
        if Self.isSecret(target) { return .refuse(.secretField) }
        guard target.isEditable else { return .refuse(.notAField) }
        if needsPerson(target, pageURL: pageURL) { return .signIn }
        if !mayType(on: pageURL) { return .ask(.types(host: Self.host(pageURL))) }
        return text.contains(where: \.isNewline) ? .ask(.lineBreaks) : .free
    }

    /// A sign-in form or page: Autopilot never fills or sends one, so a saved password is never read or used.
    private func needsPerson(_ target: AutopilotTarget, pageURL: String) -> Bool {
        target.form?.hasPassword == true || PageWatchPolicy.isSignIn(pageURL)
    }

    private func mayType(on pageURL: String) -> Bool {
        let site = Self.site(pageURL)
        return trustedSites.contains(site) || typedSites.contains(site) || URLComponents(string: pageURL).map(Self.isSearchEngineHost) == true
    }

    // MARK: The person's answers

    /// The person allowed a step. Typing is asked once a site; a control only when they chose to allow the others there too.
    public mutating func allowed(_ reason: Reason, pageURL: String, others: Bool) {
        if case .types = reason { typedSites.insert(Self.site(pageURL)) }
        if others, Self.offersOthers(reason) { controlSites.insert(Self.site(pageURL)) }
    }

    public mutating func deny(_ action: AutopilotAction, target: AutopilotTarget?, pageURL: String) {
        denied.insert(Self.denialKey(action, target: target, pageURL: pageURL))
    }

    /// Whether "Allow Others Here" is offered: only for controls Cram can't read. A recognized send, purchase, post or
    /// deletion, and every form, is asked about each time.
    public static func offersOthers(_ reason: Reason) -> Bool { reason == .unknownControl }

    /// A No stands for the same control under a new ref too, since a page that redraws gets new refs.
    private static func denialKey(_ action: AutopilotAction, target: AutopilotTarget?, pageURL: String) -> String {
        guard let target else { return action.signature }
        return "\(action.kind.rawValue)|\(site(pageURL))|\(target.tag)|\(target.name)|\(target.href ?? "")|\(action.kind == .fill ? action.text ?? "" : "")"
    }

    private static func reason(_ effect: AutopilotAction.Effect) -> Reason? {
        switch effect {
        case .none: nil
        case .sends: .sends
        case .buys: .buys
        case .posts: .posts
        case .deletes: .deletes
        case .changesAccount: .changesAccount
        }
    }

    // MARK: Addresses

    /// What the model wrote as an address: "example.com" is https.
    public static func address(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.contains("://") || trimmed.isEmpty || trimmed.contains(where: \.isWhitespace) ? trimmed : "https://" + trimmed
    }

    /// A page a run or a schedule can start on.
    public static func canStart(on url: String) -> Bool { isWeb(url) }

    /// Which of a tab's panes a saved prompt starts on, by their addresses with the focused pane's first: that one, or with the
    /// focus in a chat, a note or an empty pane the web page beside it. Nil when there is none.
    public static func startPage(of panes: [String]) -> Int? { panes.firstIndex(where: canStart) }

    static func isWeb(_ url: String) -> Bool {
        guard let u = URL(string: url), let scheme = u.scheme?.lowercased(), u.host()?.isEmpty == false else { return false }
        return scheme == "http" || scheme == "https"
    }

    static func isPublic(_ url: String) -> Bool { PageWatchPolicy.refusal(url: url, incognito: false) == nil }

    static func site(_ url: String) -> String { SiteKey.site(of: url) ?? url }

    public static func host(_ url: String) -> String { URL(string: url)?.host() ?? url }

    /// The same document, whatever its #fragment: such a link is a button as often as not.
    static func staysOnPage(_ href: String, pageURL: String) -> Bool {
        href.contains("#") && href.split(separator: "#", omittingEmptySubsequences: false).first == pageURL.split(separator: "#", omittingEmptySubsequences: false).first
    }

    /// Addresses and bare site names in the person's own words.
    static func addresses(in task: String) -> [String] {
        task.split(whereSeparator: { $0.isWhitespace || "<>\"'()[]{},;“”«»".contains($0) }).compactMap { word in
            let bare = String(word).trimmingCharacters(in: CharacterSet(charactersIn: ".!?:"))
            guard bare.contains("."), !bare.contains("@") else { return nil }
            let url = address(bare)
            guard isWeb(url), isPublic(url), let last = URL(string: url)?.host()?.split(separator: ".").last, last.count >= 2,
                  last.allSatisfy(\.isLetter) else { return nil }
            return url
        }
    }

    /// Only the results page: google.com/url forwards anywhere.
    static func isSearchEngine(_ url: URLComponents) -> Bool {
        isSearchEngineHost(url) && url.scheme?.lowercased() == "https" && url.port == nil && ["", "/", "/search", "/html", "/html/"].contains(url.path)
    }

    static func isSearchEngineHost(_ url: URLComponents) -> Bool {
        ["www.google.com", "google.com", "duckduckgo.com", "www.bing.com", "search.brave.com", "www.ecosia.org", "kagi.com", "www.startpage.com"]
            .contains(url.host?.lowercased() ?? "")
    }

    // MARK: Words

    /// Fields for passwords, one-time codes and payment cards.
    static func isSecret(_ target: AutopilotTarget) -> Bool {
        if target.type == "password" { return true }
        let tokens = target.autocomplete.split(separator: " ")
        if tokens.contains(where: { $0.hasSuffix("password") || $0 == "one-time-code" || $0.hasPrefix("cc-") }) { return true }
        guard target.isEditable else { return false }
        let text = (target.hints + " " + target.name).lowercased()
        let packed = text.filter { $0.isLetter || $0.isNumber }
        if ["password", "passwd", "passcode", "cardnumber", "creditcard", "debitcard", "ccnumber", "securitycode", "verificationcode", "onetimecode", "2fa",
            "пароль", "номеркарт", "motdepasse", "numérodecarte", "passwort", "kartennummer", "contraseña", "contrasena", "şifre", "kartnumarası",
            "密码", "密碼", "卡号", "卡號", "パスワード", "カード番号", "비밀번호", "카드번호"].contains(where: packed.contains) { return true }
        return !words(text).isDisjoint(with: ["cvv", "cvc", "cvn", "csc", "otp", "pin", "iban", "ssn"])
    }

    /// A control's name as a person reads it: exactly one of these, whatever its case, number ("Page 2") or arrow.
    static func isHarmless(_ name: String) -> Bool {
        let plain = name.lowercased().filter { $0.isLetter || $0.isWhitespace }.split(separator: " ").joined(separator: " ")
        return harmlessNames.contains(plain)
    }

    static let harmlessNames: Set<String> = [
        "next", "next page", "previous", "previous page", "prev", "back", "page", "go to page", "first page", "last page", "search", "find", "filter",
        "filters", "show filters", "sort", "sort by", "menu", "open menu", "main menu", "navigation", "close", "close menu", "close dialog", "dismiss", "not now",
        "no thanks", "skip", "more", "show more", "see more", "view more", "load more", "read more", "learn more", "show all", "see all", "view all",
        "show less", "see less", "expand", "expand all", "collapse", "collapse all", "details", "show details", "view details", "overview", "description", "reviews",
        "specifications", "play", "pause", "mute", "next slide", "previous slide", "next image", "previous image", "zoom in", "zoom out", "help",
        "reject all", "decline all", "reject all cookies", "only necessary", "necessary cookies only",
        "suivant", "page suivante", "précédent", "page précédente", "retour", "rechercher", "fermer", "voir plus", "afficher plus", "tout refuser",
        "weiter", "nächste seite", "zurück", "vorherige seite", "suchen", "schließen", "mehr anzeigen", "alle anzeigen", "alle ablehnen",
        "siguiente", "página siguiente", "anterior", "volver", "buscar", "cerrar", "ver más", "mostrar más", "rechazar todo",
        "далее", "следующая", "следующая страница", "назад", "предыдущая", "поиск", "найти", "меню", "закрыть", "показать ещё", "показать еще", "подробнее", "ещё",
        "далі", "наступна", "наступна сторінка", "попередня", "пошук", "знайти", "закрити", "показати ще", "докладніше", "ще",
        "sonraki", "sonraki sayfa", "önceki", "geri", "ara", "menü", "kapat", "daha fazla", "daha fazla göster", "tümünü göster",
        "次へ", "次のページ", "前へ", "戻る", "検索", "メニュー", "閉じる", "もっと見る", "すべて表示",
        "下一页", "上一页", "返回", "搜索", "菜单", "关闭", "更多", "显示更多", "查看全部", "下一頁", "上一頁", "搜尋", "選單", "關閉", "顯示更多",
    ]

    /// What a control's or link's name says it does. "Continue" and "OK" say nothing, so they stay unknown.
    static func risk(_ name: String) -> Reason? {
        let text = name.lowercased(), all = words(text)
        for (reason, starts, parts) in risks {
            if all.contains(where: { word in starts.contains { $0.hasSuffix("=") ? word == $0.dropLast() : word.hasPrefix($0) } }) { return reason }
            if parts.contains(where: text.contains) { return reason }
        }
        return nil
    }

    /// The same in a link's path and query names: /logout, /cart/checkout, ?action=delete.
    static func pathRisk(_ url: String) -> Reason? {
        guard let parts = URLComponents(string: url) else { return .unknownControl }
        let values = (parts.queryItems ?? []).flatMap { [$0.name, ["action", "do", "op", "cmd", "method", "_method", "task", "mode"].contains($0.name.lowercased()) ? $0.value ?? "" : ""] }
        // Long segments are an article's title: "how-to-delete-a-file" is a page to read.
        let segments = (parts.path.split(separator: "/").map(String.init) + values).map { words($0.lowercased()) }.filter { $0.count <= 2 }
        for segment in segments {
            for (reason, verbs) in pathVerbs where !segment.isDisjoint(with: verbs) { return reason }
        }
        return nil
    }

    private static let pathVerbs: [(Reason, Set<String>)] = [
        (.deletes, ["delete", "remove", "destroy", "trash", "purge", "erase", "deactivate", "cancel"]),
        (.buys, ["checkout", "purchase", "buy", "pay", "payment", "order", "subscribe", "donate"]),
        (.changesAccount, ["logout", "signout", "logoff", "signoff", "unsubscribe", "confirm", "approve", "accept", "authorize", "revoke", "disconnect", "unfollow", "follow"]),
        (.sends, ["send", "submit", "compose", "share"]),
        (.posts, ["publish", "repost", "retweet", "vote", "upvote", "downvote", "like"]),
    ]

    /// First match wins. A word start, or a whole word when it ends in "="; then text anywhere, for scripts without spaces.
    private static let risks: [(Reason, [String], [String])] = [
        (.deletes, ["delet", "remov", "eras", "trash", "discard", "destroy", "deactivat", "archive=", "clear=", "reset", "supprim", "effac", "lösch", "entfern", "elimin", "borrar",
                    "удал", "очист", "стереть", "видал", "очищ", "sil=", "kaldır", "temizle"],
         ["削除", "消去", "删除", "刪除", "移除", "清空", "삭제", "제거"]),
        (.buys, ["buy", "purchas", "pay=", "payer", "paym", "checkout", "order=", "book=", "reserv", "subscrib", "donat", "upgrad", "rent=", "bid=", "achet", "commander", "kauf", "bezahl",
                 "bestell", "compra", "pagar", "купи", "оплат", "заказ", "брон", "купит", "замов", "satın", "öde", "sipariş"],
         ["check out", "place bid", "購入", "注文", "支払", "予約", "购买", "購買", "支付", "付款", "下单", "下單", "结账", "結帳", "구매", "결제", "주문"]),
        (.posts, ["post=", "publish", "repost", "retweet", "tweet", "comment=", "reply", "répond", "publier", "veröffentlich", "antwort", "publicar", "опублик", "ответ", "опублік",
                  "відпов", "yayınla", "paylaş", "yanıtla", "like=", "vote", "upvote", "downvote", "review="],
         ["投稿", "返信", "公開", "发布", "發佈", "发表", "發表", "回复", "回覆", "评论", "게시", "답글"]),
        (.sends, ["send", "submit", "share=", "invit", "forward=", "call=", "envoy", "senden", "absenden", "teilen", "enviar", "отправ", "поделит", "надісл", "відправ", "поділ", "gönder"],
         ["送信", "共有", "发送", "發送", "提交", "分享", "보내기", "전송", "제출"]),
        (.changesAccount, ["log=", "logout", "sign=", "signout", "unsubscrib", "follow", "unfollow", "block=", "report=", "save=", "update=", "confirm", "accept", "agree", "approv", "authoriz",
                           "allow", "grant", "connect", "disconnect", "enabl", "disabl", "install", "apply=", "join", "leave=", "transfer", "merge", "rename", "enregistr", "déconnex", "accepte",
                           "speicher", "abmeld", "akzept", "guardar", "acept", "сохран", "подтверд", "принят", "выйти", "зберег", "підтверд", "прийн", "вийти", "kaydet", "onayla", "kabul", "çıkış"],
         ["保存", "同意", "確認", "ログアウト", "确认", "接受", "退出", "저장", "확인", "동의"]),
    ]

    static func words(_ text: String) -> Set<String> {
        Set(text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
    }
}
