import CraCore
import Foundation
import Testing

/// Extensions in Safari's engine, on the streaming services' pages (docs/protected-media.md, "Extensions").
struct WebKitExtensionPlanTests {
    static let bitwarden = "nngceckbapebfimnlniiiahkandclblb"
    static let onePassword = "aeblfdkhhhdcdjpifhhbdiojplfjncoa"

    @Test func onlyBitwardenRunsUnasked() {
        let none = WebKitExtensionChoices()
        #expect(none.runs(Self.bitwarden))
        #expect(!none.runs(Self.onePassword))
    }

    @Test func aChoiceIsKeptOnlyWhenItDiffersFromTheDefault() {
        let off = WebKitExtensionChoices().choosing(false, for: Self.bitwarden)
        #expect(!off.runs(Self.bitwarden) && off == WebKitExtensionChoices(off: [Self.bitwarden]))
        #expect(off.choosing(true, for: Self.bitwarden) == WebKitExtensionChoices())
        let on = WebKitExtensionChoices().choosing(true, for: Self.onePassword)
        #expect(on.runs(Self.onePassword) && on == WebKitExtensionChoices(on: [Self.onePassword]))
        #expect(on.choosing(true, for: Self.onePassword) == on)
        #expect(on.choosing(false, for: Self.onePassword) == WebKitExtensionChoices())
    }

    @Test func aFileMissingAKeyLoads() throws {
        let read = try JSONDecoder().decode(WebKitExtensionChoices.self, from: Data(#"{"on":["a"]}"#.utf8))
        #expect(read == WebKitExtensionChoices(on: ["a"]))
        #expect(try JSONDecoder().decode(WebKitExtensionChoices.self, from: JSONEncoder().encode(read)) == read)
    }

    static func item(_ id: String, version: String = "1", sites: Bool = true) -> WebKitExtensionPlan.Item {
        .init(id: id, version: version, folder: "/x/\(id)/\(version)", grantsSites: sites)
    }

    @Test func onlyWhatChangedIsLoadedAgain() {
        let loaded = [Self.item("same"), Self.item("updated"), Self.item("gone"), Self.item("withheld")]
        let wanted = [Self.item("same"), Self.item("updated", version: "2"), Self.item("withheld", sites: false), Self.item("new")]
        let c = WebKitExtensionPlan.changes(loaded: loaded, wanted: wanted)
        #expect(c.unload == ["updated", "gone", "withheld"])
        #expect(c.load == [Self.item("updated", version: "2"), Self.item("withheld", sites: false), Self.item("new")])
    }

    @Test func siteAccessWithheldInChromeIsWithheldHere() {
        #expect(!WebKitExtensionPlan.Item.grantsSites(settings: ["withholding_permissions": true]))
        #expect(WebKitExtensionPlan.Item.grantsSites(settings: ["withholding_permissions": false]))
        #expect(WebKitExtensionPlan.Item.grantsSites(settings: nil))
        #expect(WebKitExtensionPlan.withheldPermissions.contains("nativeMessaging"))
    }

    @Test func whatAnExtensionMayOpen() throws {
        let base = try #require(URL(string: "webkit-extension://abc/"))
        func open(_ s: String?, used: Bool) -> WebKitExtensionPlan.Opening {
            WebKitExtensionPlan.opening(s.flatMap { URL(string: $0) }, base: base, used: used)
        }
        #expect(open("webkit-extension://abc/popup/index.html", used: false) == .ownWindow)
        #expect(open("webkit-extension://other/popup.html", used: true) == .nothing)
        #expect(open("https://bitwarden.com/browser-start/", used: false) == .nothing)
        #expect(open("https://vault.bitwarden.com/", used: true) == .tab)
        #expect(open("file:///etc/passwd", used: true) == .nothing)
        #expect(open("javascript:alert(1)", used: true) == .nothing)
        #expect(open(nil, used: true) == .nothing)
    }

    /// The switch in an extension's right-click menu, only where this Mac's WebKit runs extensions.
    @Test func theMenuHasTheSwitchWhereWebKitRunsExtensions() {
        let rows = ExtensionActionMenu.rows(name: "A", hasOptions: true, fromWebStore: true, runsInSafariEngine: true)
        #expect(Array(rows[3...6]) == [.siteAccess, .safariEngine(on: true), .options, .remove])
        #expect(!ExtensionActionMenu.rows(name: "A", hasOptions: true, fromWebStore: true).contains(.safariEngine(on: true)))
        #expect(ExtensionActionMenu.Row.safariEngine(on: false).title == "Run on Safari’s Engine Pages")
    }
}
