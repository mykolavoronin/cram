@testable import CraCore
import Testing

/// Cram is Cra under its own name: the texts in the code and the translations keep saying "Cra" (ProductName).
struct ProductNameTests {
    @Test(arguments: [
        ("Quit Cra?", "Quit Cram?"), ("Cra", "Cram"), ("Cra.app and Cra’s tabs", "Cram.app and Cram’s tabs"),
        ("Craft, CraDev and CRA_DATA_DIR", "Craft, CraDev and CRA_DATA_DIR"), ("MyCra", "MyCra"),
        ("Cra’yı kapat", "Cram’ı kapat"), ("Cra’nın", "Cram’ın"), ("Cra’da", "Cram’da"), ("Cra'yla", "Cram'la"),
        ("Закрыть Cra?", "Закрыть Cram?"), ("Craと", "Cramと"), ("", ""),
    ])
    func theWordBecomesTheName(text: String, named: String) {
        #expect(ProductName.apply(text, name: "Cram") == named)
        #expect(ProductName.apply(text, name: "Cra") == text)
    }

    @Test func everyTextOfACatalogHasTheNameButNotTheValues() {
        let danish = L10nCatalog(language: "da", strings: ["Quit Cra?": "Vil du afslutte Cra?", "Open %@ in Cra": "Åbn %@ i Cra"],
                                 productName: "Cram")
        let title = "Cra"
        #expect(danish.text("Quit Cra?") == "Vil du afslutte Cram?")
        #expect(danish.text("Open \(title) in Cra") == "Åbn Cra i Cram")
        #expect(danish.text("Hide Cra") == "Hide Cram")
        #expect(danish.text("Close \(title) in Cra") == "Close Cra in Cram")
        #expect(danish.lookup("quit.verb", english: "Quit Cra") == "Quit Cram")
        #expect(L10nCatalog(language: "en", strings: [:], productName: "Cra").text("Quit Cra?") == "Quit Cra?")
    }

    /// Settings ▸ AI ▸ Agents names the command Cram installs, in every language.
    @Test func theCommandsRowNamesCramsCommand() {
        let russian = ["The cra command": "Команда cra"]
        #expect(L10nCatalog(language: "ru", strings: russian, productName: "Cram").text("The cra command") == "Команда cram")
        #expect(L10nCatalog(language: "en", strings: [:], productName: "Cram").text("The cra command") == "The cram command")
        #expect(L10nCatalog(language: "ru", strings: russian, productName: "Cra").text("The cra command") == "Команда cra")
    }

    /// A link to Cra's sponsors, Discord or help isn't Cram's: it keeps the name of where it goes.
    @Test func textsAboutCraItselfKeepItsName() {
        let danish = L10nCatalog(language: "da", strings: ["Support Cra…": "Støt Cra…"], productName: "Cram")
        #expect(danish.text("Support Cra…") == "Støt Cra…")
        #expect(danish.text("Sponsor Cra") == "Sponsor Cra")
        #expect(danish.text("This copy can’t use the Mac’s passkeys. Cra from crabrowser.app can.").hasSuffix("Cra from crabrowser.app can."))
        for text in ProductName.aboutCra { #expect(danish.text(L10nString(stringLiteral: text)).contains("Cra")) }
    }

    @Test func cramsOwnReleasesAndRepository() {
        #expect(OwnSite.releaseNotes(from: .helpMenu, original: false) == "https://github.com/mykolavoronin/cram/releases")
        #expect(OwnSite.share(original: false) == "https://github.com/mykolavoronin/cram")
        #expect(OwnSite.cram.hasSuffix(UpdateSource.repository))
        let links = HelpMenuLinks.links(original: false)
        #expect(!links.contains { $0.url?.contains("/issues") == true })
        #expect(links.count == HelpMenuLinks.links(original: true).count - 1)
    }

    @Test func theCommandsStandBesideCras() {
        #expect(MCPCommandLineInstall.commandName(bundleIdentifier: "io.github.mykolavoronin.cram") == "cram")
        #expect(MCPCommandLineInstall.commandName(bundleIdentifier: "io.github.mykolavoronin.cramtest") == "cram-test")
        #expect(MCPCommandLineInstall.commandName(bundleIdentifier: "io.github.mykolavoronin.cram.scenarios") == "cram")
        #expect(MCPCommandLineInstall.commandName(bundleIdentifier: "dk.kildahl.cra.scenarios") == "cra")
        #expect(MCPCommandLineInstall.named("Usage: cra [--json] schema <tool>", command: "cram", product: "Cram") == "Usage: cram [--json] schema <tool>")
        #expect(MCPCommandLineInstall.named("Run `cra tools`; cra.help() lists Cra's", command: "cram", product: "Cram")
            == "Run `cram tools`; cra.help() lists Cram's")
        #expect(MCPCommandLineInstall.named("Usage: cra tools", command: "cra", product: "Cra") == "Usage: cra tools")
    }

    @Test func crashReportsAreTheAppsOwnAndItsEngines() {
        #expect(DiagnosticsRedaction.isCraCrashReport("Cram-2026-12-25-150000.ips", app: "Cram"))
        #expect(DiagnosticsRedaction.isCraCrashReport("Cra Helper (Renderer)-2026-12-25-150000.ips", app: "Cram"))
        #expect(!DiagnosticsRedaction.isCraCrashReport("Cra-2026-12-25-150000.ips", app: "Cram"))
    }
}
