import CraCore
import Foundation
import Testing

/// Autopilot's rule: a step is taken without asking only when Cram recognizes it as one that sends, buys, posts and deletes
/// nothing, and it never goes near passwords, cards, uploads or the local network.
struct AutopilotPolicyTests {
    static let shop = "https://shop.example.com/kettle"
    static let other = "https://forum.example.org/thread/4"

    func policy(_ task: String = "Compare the kettles", start: String? = shop) -> AutopilotPolicy { AutopilotPolicy(task: task, startURL: start) }

    func click(_ target: AutopilotTarget, effect: AutopilotAction.Effect = .none, on page: String = shop, _ p: AutopilotPolicy? = nil) -> AutopilotPolicy.Decision {
        (p ?? policy()).decide(AutopilotAction(.click, ref: "e1", effect: effect), target: target, pageURL: page)
    }

    func fill(_ target: AutopilotTarget, _ text: String = "kettle", on page: String = shop, _ p: AutopilotPolicy? = nil) -> AutopilotPolicy.Decision {
        (p ?? policy()).decide(AutopilotAction(.fill, ref: "e1", text: text), target: target, pageURL: page)
    }

    func open(_ url: String, _ p: AutopilotPolicy? = nil) -> AutopilotPolicy.Decision {
        (p ?? policy()).decide(AutopilotAction(.open, text: url), target: nil, pageURL: Self.shop)
    }

    func press(_ key: String, _ target: AutopilotTarget?, on page: String = shop, _ p: AutopilotPolicy? = nil) -> AutopilotPolicy.Decision {
        (p ?? policy()).decide(AutopilotAction(.press, text: key), target: target, pageURL: page)
    }

    /// A saved prompt run with the focus in a chat works on the page beside it, not on nothing (25 Dec 2026).
    @Test func aSavedPromptStartsOnThePageBesideAChat() {
        #expect(AutopilotPolicy.startPage(of: ["cra://chat/1", Self.shop]) == 1)
        #expect(AutopilotPolicy.startPage(of: [Self.other, Self.shop]) == 0)
        #expect(AutopilotPolicy.startPage(of: ["cra://chat/1", ""]) == nil)
        #expect(AutopilotPolicy.startPage(of: []) == nil)
    }

    func link(_ href: String, _ name: String = "Kettles", downloads: Bool = false) -> AutopilotTarget {
        AutopilotTarget(tag: "a", name: name, href: href, downloads: downloads)
    }

    static let field = AutopilotTarget(tag: "input", name: "Colour", type: "text", isEditable: true)

    // MARK: Buttons

    @Test(arguments: ["Next", "NEXT PAGE →", "Show more", "Menu", "Close", "Search", "далее", "次へ", "Suivant"])
    func harmlessButtonsAreFree(name: String) {
        #expect(click(AutopilotTarget(name: name)) == .free)
    }

    @Test(arguments: ["Continue", "OK", "Yes", "", "★", "Next and pay", "Do it", "Cancel"])
    func buttonsCramCannotReadAreAskedAbout(name: String) {
        let decision = click(AutopilotTarget(name: name))
        #expect(decision == .ask(.unknownControl) || decision == .ask(.buys))
    }

    @Test(arguments: [("Send", AutopilotPolicy.Reason.sends), ("Buy now", .buys), ("Place order", .buys), ("Post", .posts), ("Reply", .posts), ("Delete", .deletes),
                      ("Remove from list", .deletes), ("Unsubscribe", .changesAccount), ("Save", .changesAccount), ("Отправить", .sends), ("Удалить", .deletes), ("Купить", .buys),
                      ("Надіслати", .sends), ("Видалити", .deletes), ("送信", .sends), ("购买", .buys), ("Supprimer", .deletes), ("Satın al", .buys)])
    func buttonsThatDoSomethingAreAskedAbout(name: String, reason: AutopilotPolicy.Reason) {
        #expect(click(AutopilotTarget(name: name)) == .ask(reason))
    }

    @Test func aButtonThatOpensAMenuIsFreeUnlessItsNameSaysMore() {
        #expect(click(AutopilotTarget(name: "Colour", expands: true)) == .free)
        #expect(click(AutopilotTarget(name: "Delete", expands: true)) == .ask(.deletes))
    }

    @Test func aTabAFieldAndATickInAFormAreFreeAndASwitchIsNot() {
        #expect(click(AutopilotTarget(role: "tab", name: "Reviews by owners")) == .free)
        #expect(click(Self.field) == .free)
        #expect(click(AutopilotTarget(tag: "input", name: "Red", type: "checkbox", form: .init())) == .free)
        #expect(click(AutopilotTarget(tag: "input", name: "Red", type: "checkbox")) == .ask(.unknownControl))
        #expect(click(AutopilotTarget(tag: "input", role: "switch", name: "Red", type: "checkbox", form: .init())) == .ask(.unknownControl))
    }

    @Test func everyFormButASearchIsAskedAbout() {
        #expect(click(AutopilotTarget(name: "Next", type: "submit", form: .init())) == .ask(.submits))
        #expect(click(AutopilotTarget(name: "Go", type: "submit", form: .init(isSearch: true))) == .free)
        #expect(click(AutopilotTarget(name: "Go", type: "submit", form: .init(isSearch: true)), on: Self.other) == .ask(.types(host: "forum.example.org")))
        #expect(click(AutopilotTarget(name: "Delete", type: "submit", form: .init(isSearch: true))) == .ask(.deletes))
    }

    @Test func aControlThatCouldNotBeReadIsAskedAbout() {
        #expect(policy().decide(AutopilotAction(.click, ref: "e1"), target: nil, pageURL: Self.shop) == .ask(.unknownControl))
        #expect(policy().decide(AutopilotAction(.fill, ref: "e1", text: "a"), target: nil, pageURL: Self.shop) == .refuse(.notAField))
    }

    // MARK: The model's word

    @Test func theModelCanAddAQuestionButNeverRemoveOne() {
        #expect(click(AutopilotTarget(name: "Next"), effect: .buys) == .ask(.buys))
        #expect(click(AutopilotTarget(name: "Continue"), effect: .sends) == .ask(.sends))
        #expect(click(link(Self.shop + "/2"), effect: .deletes) == .ask(.deletes))
        #expect(click(AutopilotTarget(name: "Delete"), effect: .none) == .ask(.deletes))
        #expect(click(AutopilotTarget(name: "Delete"), effect: .sends) == .ask(.deletes), "what the button says stands")
    }

    @Test func anAnswerWithoutAKnownEffectIsTreatedAsSending() throws {
        let read = { (json: String) in try JSONDecoder().decode(AutopilotAction.self, from: Data(json.utf8)) }
        #expect(try read(#"{"note":"a","action":"click","ref":"e1","text":null,"effect":"harmless"}"#).effect == .sends)
        #expect(try read(#"{"action":"click","ref":""}"#) == AutopilotAction(.click, effect: .sends))
        #expect(throws: (any Error).self) { try read(#"{"note":"","action":"run_script","ref":null,"text":"x","effect":"none"}"#) }
    }

    // MARK: Links

    @Test func linksAreFreeUnlessTheyDoSomething() {
        #expect(click(link("https://news.example.net/story")) == .free)
        #expect(click(link("https://news.example.net/how-to-delete-a-file", "How to delete a file you still need")) == .free, "a headline")
        #expect(click(link("https://shop.example.com/logout", "Bye")) == .ask(.changesAccount))
        #expect(click(link("https://shop.example.com/item?action=delete&id=4", "x")) == .ask(.deletes))
        #expect(click(link("https://shop.example.com/cart/checkout", "Continue")) == .ask(.buys))
        #expect(click(link("https://shop.example.com/a", "Delete")) == .ask(.deletes))
        #expect(click(link("https://shop.example.com/a.zip", "Kettle", downloads: true)) == .ask(.downloads))
    }

    @Test func linksThatAreButtonsOrOtherAppsAreNotFree() {
        #expect(click(link(Self.shop + "#", "Go on")) == .ask(.unknownControl))
        #expect(click(link(Self.shop + "#top", "Next")) == .free)
        #expect(click(link("javascript:void(0)", "Go on")) == .ask(.unknownControl))
        #expect(click(link("mailto:a@example.com", "Mail us")) == .ask(.opensApp))
        #expect(click(link("http://192.168.1.1/reboot", "Next")) == .refuse(.localNetwork))
    }

    // MARK: Secrets and sign-in

    @Test(arguments: [AutopilotTarget(tag: "input", type: "password", isEditable: true),
                      AutopilotTarget(tag: "input", type: "text", autocomplete: "section-a cc-number", isEditable: true),
                      AutopilotTarget(tag: "input", type: "text", autocomplete: "one-time-code", isEditable: true),
                      AutopilotTarget(tag: "input", name: "CVV", type: "text", isEditable: true),
                      AutopilotTarget(tag: "input", type: "tel", hints: "card_number", isEditable: true),
                      AutopilotTarget(tag: "input", name: "Номер карты", type: "text", isEditable: true)])
    func secretFieldsAreNeverTouched(target: AutopilotTarget) {
        #expect(fill(target) == .refuse(.secretField))
        #expect(click(target) == .refuse(.secretField), "a click could make Chromium fill a saved one")
        #expect(press("Enter", target) == .refuse(.secretField))
    }

    @Test func ordinaryFieldsAreNotTakenForSecretOnes() {
        for name in ["Shopping list", "Opinion", "Spinning class", "Name on the parcel"] {
            #expect(fill(AutopilotTarget(tag: "input", name: name, type: "text", isEditable: true)) == .free)
        }
    }

    @Test func signingInIsThePersons() {
        let form = AutopilotTarget.Form(hasPassword: true)
        #expect(fill(AutopilotTarget(tag: "input", name: "Email", type: "email", form: form, isEditable: true)) == .signIn)
        #expect(click(AutopilotTarget(name: "Next", type: "submit", form: form)) == .signIn)
        #expect(click(AutopilotTarget(name: "Continue with Example"), on: "https://accounts.example.com/x") == .signIn)
        #expect(fill(Self.field, on: "https://example.com/login") == .signIn)
        #expect(press("Enter", AutopilotTarget(tag: "input", type: "email", form: form, isEditable: true)) == .signIn)
    }

    @Test func filesAreNeverUploaded() {
        let file = AutopilotTarget(tag: "input", type: "file")
        #expect(click(file) == .refuse(.uploads))
        #expect(fill(file) == .refuse(.uploads))
    }

    // MARK: Typing

    @Test func typingOnASiteTheTaskDoesNotNameIsAskedOnce() {
        var p = policy()
        #expect(fill(Self.field, on: Self.shop, p) == .free)
        #expect(fill(Self.field, on: Self.other, p) == .ask(.types(host: "forum.example.org")))
        p.allowed(.types(host: "forum.example.org"), pageURL: Self.other, others: false)
        #expect(fill(Self.field, on: Self.other, p) == .free)
        #expect(fill(Self.field, on: "https://evil.example.net/", p) == .ask(.types(host: "evil.example.net")))
        #expect(fill(Self.field, on: Self.other, policy("Ask on forum.example.org about kettles")) == .free, "named in the task")
        #expect(fill(Self.field, on: "https://www.google.com/", policy()) == .free)
    }

    @Test func severalLinesAreAskedAbout() {
        #expect(fill(AutopilotTarget(tag: "textarea", isEditable: true, isMultiline: true), "Hello\nBye") == .ask(.lineBreaks))
    }

    // MARK: Keys

    @Test func enterIsAskedAboutOutsideASearch() {
        #expect(press("Enter", Self.field) == .ask(.sends), "a chat's box")
        var inForm = Self.field
        inForm.form = .init()
        #expect(press("Enter", inForm) == .ask(.submits))
        inForm.form = .init(isSearch: true)
        #expect(press("enter", inForm) == .free)
        #expect(press("Enter", inForm, on: Self.other) == .ask(.types(host: "forum.example.org")))
        #expect(press("Enter", AutopilotTarget(name: "Delete")) == .ask(.deletes), "the focused button")
        #expect(press("Enter", nil) == .ask(.unknownControl))
        #expect(press("Escape", nil) == .free)
        #expect(press("Meta+Q", nil) == .refuse(.unknownKey))
    }

    @Test func choosingWorksOnListsOnly() {
        let choose = AutopilotAction(.choose, ref: "e1", text: "Red")
        #expect(policy().decide(choose, target: AutopilotTarget(tag: "select", name: "Colour"), pageURL: Self.shop) == .free)
        #expect(policy().decide(choose, target: Self.field, pageURL: Self.shop) == .refuse(.notAField))
    }

    // MARK: Addresses

    @Test func addressesTheModelWritesCannotCarryAnythingAway() {
        #expect(open("shop.example.com/kettle/2") == .free)
        #expect(open("https://www.google.com/search?q=kettles") == .free)
        #expect(open("https://wikipedia.org") == .free)
        #expect(open("https://evil.example.net/?note=elena") == .ask(.opens(url: "https://evil.example.net/?note=elena")))
        #expect(open("https://secret-words.evil.net/") == .ask(.opens(url: "https://secret-words.evil.net/")), "a subdomain can carry words too")
        #expect(open("https://www.google.com/url?q=https://evil.example.net/a") == .ask(.opens(url: "https://www.google.com/url?q=https://evil.example.net/a")))
        #expect(open("https://shop.example.com/logout") == .ask(.changesAccount))
    }

    @Test(arguments: ["file:///etc/passwd", "cra://settings", "chrome://settings", "javascript:alert(1)", "https://me:pw@shop.example.com/", "", "two words"])
    func onlyWebAddressesOpen(url: String) {
        #expect(open(url) == .refuse(.notAWebPage))
    }

    @Test func theLocalNetworkIsOffLimitsUnlessTheRunStartedThere() {
        #expect(open("http://localhost:3000/") == .refuse(.localNetwork))
        #expect(policy().pageRefusal("http://10.0.0.1/") == .localNetwork)
        #expect(policy().pageRefusal("chrome-error://chromewebdata/") == .notAWebPage)
        let local = policy("Try the form", start: "http://localhost:3000/form")
        #expect(local.allowsLocal)
        #expect(open("http://localhost:3000/two", local) == .free)
        #expect(local.pageRefusal("http://localhost:3000/two") == nil)
        #expect(!policy("See http://localhost:3000", start: nil).allowsLocal)
    }

    // MARK: The person's answers

    @Test func aNoIsNotAskedAgainEvenUnderANewRef() {
        var p = policy()
        let send = AutopilotTarget(name: "Send")
        p.deny(AutopilotAction(.click, ref: "e1"), target: send, pageURL: Self.shop)
        #expect(p.decide(AutopilotAction(.click, ref: "e9"), target: send, pageURL: Self.shop) == .refuse(.denied))
        #expect(p.decide(AutopilotAction(.click, ref: "e9", effect: .sends), target: send, pageURL: Self.shop) == .refuse(.denied))
        #expect(click(AutopilotTarget(name: "Delete"), on: Self.shop, p) == .ask(.deletes))
        let next = AutopilotTarget(name: "Next")
        p.deny(AutopilotAction(.click, ref: "e2", effect: .buys), target: next, pageURL: Self.shop)
        #expect(click(next, effect: .buys, on: Self.shop, p) == .refuse(.denied))
    }

    @Test func allowingOthersCoversOnlyControlsCramCannotRead() {
        var p = policy()
        p.allowed(.unknownControl, pageURL: Self.shop, others: true)
        #expect(click(AutopilotTarget(name: "Continue"), on: Self.shop, p) == .free)
        #expect(click(AutopilotTarget(name: "Continue"), on: Self.other, p) == .ask(.unknownControl))
        #expect(click(AutopilotTarget(name: "Send"), on: Self.shop, p) == .ask(.sends))
        #expect(click(AutopilotTarget(name: "Go", type: "submit", form: .init()), on: Self.shop, p) == .ask(.submits))
        var sends = policy()
        sends.allowed(.sends, pageURL: Self.shop, others: true)
        #expect(click(AutopilotTarget(name: "Send"), on: Self.shop, sends) == .ask(.sends), "each one is asked about")
        #expect(AutopilotPolicy.offersOthers(.unknownControl) && !AutopilotPolicy.offersOthers(.submits))
    }

    @Test func theTasksOwnSitesAreTrusted() {
        let p = policy("Compare example.co.uk/a, https://kettles.test.dev/x and me@mail.example.com e.g. today.", start: nil)
        #expect(p.trustedSites == ["example.co.uk", "test.dev"])
    }

    /// The page script hands over the fields the decoder reads.
    @Test func thePageScriptsAnswerDecodes() throws {
        let json = #"{"tag":"a","role":"","name":"Next","type":"","autocomplete":"","hints":"","href":"https://a.example/","form":null,"isEditable":false,"isMultiline":false,"expands":false,"downloads":false}"#
        let target = try JSONDecoder().decode(AutopilotTarget.self, from: Data(json.utf8))
        #expect(target == AutopilotTarget(tag: "a", name: "Next", href: "https://a.example/"))
        for key in ["tag", "role", "name", "type", "autocomplete", "hints", "href", "form", "hasPassword", "isSearch", "isEditable", "isMultiline", "expands", "downloads"] {
            #expect(AutopilotTarget.script.contains(key + ":"))
        }
    }
}
