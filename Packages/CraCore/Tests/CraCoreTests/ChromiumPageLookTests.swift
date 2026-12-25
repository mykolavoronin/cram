import Foundation
import Testing
@testable import CraCore

/// Chromium's own pages in Cram's look (Elena, 25 Dec 2026).
struct ChromiumPageLookTests {
    /// The quietest and loudest colours a space can have, and none.
    static let colours: [String?] = [nil, "#5B5BD6", "#E9B949", "#FFFFFF", "#000000", "#FFF200", "#0A0A40", "#808080"]

    static func rgb(_ hex: String?) -> RGB? { hex.flatMap(HexColor.components).map { RGB($0.r, $0.g, $0.b) } }

    @Test(arguments: colours, [false, true])
    func everythingReadsWhateverTheSpacesColour(_ hex: String?, dark: Bool) {
        let p = ChromiumPageLook.Palette(accent: Self.rgb(hex), dark: dark)
        for ground in [p.ground, p.card, p.chosen] {
            for text in [p.ink, p.secondary, p.accent] {
                #expect(ChromiumPageLook.contrast(text, ground) >= ChromiumPageLook.minimumContrast)
            }
        }
        #expect(ChromiumPageLook.contrast(p.onAccent, p.accent) >= ChromiumPageLook.minimumContrast)
    }

    @Test func noColourMeansPlainPaper() throws {
        for dark in [false, true] {
            let paper = try #require(HexColor.components(NoteLook.paper(dark: dark)))
            #expect(ChromiumPageLook.Palette(accent: nil, dark: dark).ground == RGB(paper.r, paper.g, paper.b))
        }
    }

    /// A site can't get the look by its address: both scripts ask the document for its scheme first, which a site
    /// can't have.
    @Test func onlyChromiumsOwnDocumentsAreStyled() throws {
        let builtIn = ChromiumPageLook.builtInScript(accent: "#5B5BD6"), error = ChromiumPageLook.errorScript
        let first = { (script: String) in script.split(separator: "\n").dropFirst().first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "" }
        #expect(first(builtIn) == "if (location.protocol !== 'chrome:') return;")
        #expect(first(error).hasPrefix("if (location.protocol !== 'chrome-error:'"))
        #expect(ChromiumPageLook.isBuiltIn("chrome://settings/") && ChromiumPageLook.isBuiltIn("CHROME://history"))
        for url in ["https://chrome.com/", "https://a.test/?chrome://settings", "chrome-extension://abc/", "chrome-error://chromewebdata/", ""] {
            #expect(!ChromiumPageLook.isBuiltIn(url))
        }
    }

    /// Warnings keep their words, icon and buttons: nothing is hidden but the empty spacer of a page that didn't load,
    /// no text is added, and Safe Browsing's red page isn't named at all.
    @Test func warningsKeepWhatTheySay() {
        let css = ChromiumPageLook.errorCSS()
        #expect(!ChromiumPageLook.warnings.contains("safe-browsing") && !css.contains("safe-browsing"))
        #expect(css.components(separatedBy: "display: none").count == 2)
        #expect(!css.contains("visibility") && !css.contains("order:") && !css.contains("content: '"))
        // The face replaces the "couldn't be reached" picture only, never a warning's red one.
        for rule in css.components(separatedBy: "}") where rule.contains(".icon") { #expect(rule.contains("body.neterror")) }
    }

    @Test func cornersAndShadowsAreTheAppsOwn() {
        let parts = ChromiumPageLook.partsCSS(accent: nil), page = ChromiumPageLook.builtInCSS(accent: nil)
        #expect(page.contains("--cr-card-border-radius: \(Int(Design.Radius.menu))px"))
        #expect(page.contains("--cr-dialog-border-radius: \(Int(Design.Radius.menu))px"))
        #expect(parts.contains(":host(cr-button) { border-radius: \(Int(Design.Radius.dialogButton))px"))
        #expect(parts.contains("\(Design.Motion.hover)s"))
    }

    /// The styles go into the script as text: a quote or line break in them must not end it.
    @Test func theStylesReachTheScriptWhole() throws {
        let script = ChromiumPageLook.builtInScript(accent: "#5B5BD6")
        let line = try #require(script.split(separator: "\n").first { $0.contains("const css = ") })
        let json = line.trimmingCharacters(in: .whitespaces).dropFirst("const css = ".count).dropLast()
        let css = try JSONDecoder().decode([String].self, from: Data(json.utf8))
        #expect(css == [ChromiumPageLook.builtInCSS(accent: Self.rgb("#5B5BD6")), ChromiumPageLook.partsCSS(accent: Self.rgb("#5B5BD6"))])
    }

    @Test func aBrokenColourLeavesThePagePlain() {
        #expect(ChromiumPageLook.builtInScript(accent: "nonsense") == ChromiumPageLook.builtInScript(accent: nil))
    }

    /// The host and the system's message come from outside.
    @Test func safarisErrorPageEscapesWhatItShows() {
        let page = ChromiumPageLook.webKitErrorPage(host: "a.test", message: "<script>x</script> & more", title: "This page couldn’t load")
        #expect(!page.contains("<script>") && page.contains("&lt;script&gt;x&lt;/script&gt; &amp; more"))
        #expect(page.contains("<h1>This page couldn’t load</h1>") && page.contains("prefers-color-scheme: dark"))
    }
}
