import CraCore
import Testing

/// Search with Cra and Open in Cra, in other apps' Services menu.
struct ServiceTextTests {
    @Test func openInCraFindsTheAddressInTheSelection() {
        #expect(ServiceText.address(in: "https://example.org/a?b=1") == "https://example.org/a?b=1")
        #expect(ServiceText.address(in: "See https://example.org/a, then call me.") == "https://example.org/a")
        #expect(ServiceText.address(in: "example.org/a")?.hasSuffix("://example.org/a") == true)
    }

    @Test func otherTextHasNoAddressToOpen() {
        for text in [nil, "", "just some words", "me@example.org", "file:///etc/hosts", "javascript:alert(1)"] as [String?] {
            #expect(ServiceText.address(in: text) == nil, "\(text ?? "nil")")
        }
    }

    @Test func searchTakesTheSelectionOnOneLine() {
        #expect(ServiceText.query(from: "  two\n lines ") == "two lines")
        #expect(ServiceText.query(from: " \n") == nil)
        #expect(ServiceText.query(from: nil) == nil)
        #expect(ServiceText.query(from: String(repeating: "a", count: 5000))?.count == 2048, "a long selection is cut, not dropped")
    }
}
