import CraCore
import Testing

/// An address's path as people read it (discussion #240): Cyrillic, Chinese and accented paths showed as %D0%9A….
struct ReadableAddressTests {
    @Test(arguments: [
        ("https://uk.wikipedia.org/wiki/%D0%9A%D0%B8%D1%97%D0%B2", "https://uk.wikipedia.org/wiki/Київ"),
        ("https://ja.wikipedia.org/wiki/%E6%9D%B1%E4%BA%AC?q=%e6%9d%b1", "https://ja.wikipedia.org/wiki/東京?q=東"),
        ("https://a.example/caf%C3%A9%20noir", "https://a.example/café%20noir"),
        ("https://a.example/%E0%A4%95%E0%A4%BF", "https://a.example/कि"),
    ])
    func lettersAreRead(url: String, shown: String) {
        #expect(ReadableAddress.decoded(url) == shown)
        #expect(ChromePageAddress.readable(url) == shown)
    }

    /// What could make the text pass for another address stays escaped.
    @Test(arguments: [
        "https://a.example/a%2Fb%3Fc%23d%25",   // separators
        "https://a.example/%E2%80%AEgpj.exe",   // right-to-left override
        "https://a.example/a%E2%80%8Bb",        // zero-width space
        "https://a.example/a%E3%85%A4b",        // a letter that draws nothing
        "https://a.example/%CC%81",             // an accent with no letter under it
        "https://a.example/%FF%D0",             // not UTF-8
        "https://a.example/%D0%9",              // cut short
        "https://%D0%9A.example/",              // the host is IDNDisplay's
        "https://a.example/plain",
    ])
    func anythingElseStaysEscaped(url: String) {
        #expect(ReadableAddress.decoded(url) == url)
    }

    @Test func theToolbarsFullAddressIsReadable() {
        let shown = ToolbarAddressText.make(url: "https://uk.wikipedia.org/wiki/%D0%9A%D0%B8%D1%97%D0%B2", host: "uk.wikipedia.org", showsFullURL: true)
        #expect(shown.path == "/wiki/Київ")
    }
}
