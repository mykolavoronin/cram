import CraCore
import Foundation
import Testing

/// Numbers, sizes and short times in Cra's language (discussion #240). They were English inside translated text.
struct L10nNumbersTests {
    private static func shown(_ language: String, _ strings: [String: String] = [:], _ text: () -> String) -> String {
        L10n.using(L10nCatalog(language: language, strings: strings), text)
            .replacingOccurrences(of: "\u{A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
    }

    private static let french = ["%@ KB": "%@ ko", "%@ MB": "%@ Mo", "%@ GB": "%@ Go", "%@ TB": "%@ To", "%@/s": "%@/s"]

    @Test func sizesTakeTheLanguagesDecimalsAndUnits() {
        #expect(Self.shown("fr", Self.french) { DownloadRow.bytes(1_540_000_000) } == "1,5 Go")
        #expect(Self.shown("fr", Self.french) { DownloadRow.bytes(12_400) } == "12 ko")
        #expect(Self.shown("fr", Self.french) { DownloadRow.bytes(2_000_000_000_000) } == "2 To")
        #expect(Self.shown("fr", Self.french) { DownloadRow.progress(4_700_000, of: 24_000_000) } == "4,7/24,0 Mo")
        #expect(Self.shown("fr", Self.french) { DownloadRow.speedText(9_700_000) ?? "" } == "9,7 Mo/s")
        #expect(DownloadRow.speedText(9_700_000) == "9.7 MB/s")
    }

    @Test func shortTimesTakeTheLanguagesUnits() {
        let ukrainian = Self.shown("uk") { DownloadRow.remaining(65) }
        #expect(ukrainian.contains("хв") && ukrainian.contains("с") && !ukrainian.contains("m"))
        #expect(Self.shown("zh-Hans") { L10n.shortTime(hours: 2) }.contains("小时"))
        #expect(Self.shown("fr") { L10n.shortTime(minutes: 12) }.hasPrefix("12"))
        // English is Arc's own, letter for letter.
        #expect(DownloadRow.remaining(65) == "1m 5s")
        #expect(L10n.shortTime() == "0s")
        #expect(L10n.shortTime(days: 3) == "3d")
    }

    @Test func thousandsAreSetApartTheLanguagesWay() {
        #expect(L10n.number(26_332) == "26,332")
        #expect(Self.shown("uk") { L10n.number(26_332) } == "26 332")
        #expect(Self.shown("tr") { L10n.number(26_332) } == "26.332")
        #expect(Self.shown("uk", ["%@ domains": "%@ доменів"]) { CustomBlocklist.summary(domains: 26_332, skippedRules: 0) } == "26 332 доменів")
    }

    @Test func listsTakeTheLanguagesComma() {
        #expect(L10n.list(["Work", "Home"]) == "Work, Home")
        #expect(Self.shown("ja", [", ": "、"]) { L10n.list(["仕事", "家"]) } == "仕事、家")
    }
}
