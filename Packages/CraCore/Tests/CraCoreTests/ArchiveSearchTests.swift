import CraCore
import Foundation
import Testing

/// Library ▸ Archived Tabs' search.
struct ArchiveSearchTests {
    private func entry(_ title: String, _ url: String) -> ArchivedItem {
        ArchivedItem(archivedAt: Date(timeIntervalSince1970: 0), reason: .manual, sourceSpaceID: nil, wasPinned: false,
                     item: .tab(url, title: title, parent: nil))
    }

    private var archive: [ArchivedItem] {
        [entry("Swift Forums", "https://forums.swift.org"), entry("News", "https://example.com/SWIFT"),
         entry("Café Swan", "https://cafe.example"), entry("Weather", "https://weather.example")]
    }

    private func titles(_ found: [ArchivedItem]) -> [String] { found.map(\.item.displayTitle) }

    @Test func findsTitlesAndAddressesInTheArchivesOrder() {
        var search = ArchiveSearch()
        #expect(titles(search.matches("swift", in: archive, version: 1)) == ["Swift Forums", "News"])
        #expect(titles(search.matches("café", in: archive, version: 1)) == ["Café Swan"])
        #expect(titles(search.matches("cafe", in: archive, version: 1)) == ["Café Swan"], "accents don't matter (SearchFold)")
        #expect(search.matches("nothing", in: archive, version: 1).isEmpty)
    }

    /// Accents don't have to be typed, and an address is found as it reads and as it is written.
    @Test func findsWithoutAccentsAndInReadableAddresses() {
        let archive = [entry("École normale", "https://ens.example"), entry("Wiki", "https://uk.wikipedia.org/wiki/%D0%9A%D0%B8%D1%97%D0%B2")]
        var search = ArchiveSearch()
        #expect(titles(search.matches("ecole", in: archive, version: 1)) == ["École normale"])
        #expect(titles(search.matches("École", in: archive, version: 1)) == ["École normale"])
        #expect(titles(search.matches("київ", in: archive, version: 1)) == ["Wiki"])
        #expect(titles(search.matches("%d0%9a", in: archive, version: 1)) == ["Wiki"])
    }

    /// Letter by letter, back again and on to another word: each step finds what a search of its own would.
    @Test func typingFindsWhatAFreshSearchDoes() {
        let archive = archive
        var search = ArchiveSearch()
        for needle in ["s", "sw", "swi", "swif", "sw", "swa", "w", "we", "example", "example.com", "e"] {
            var fresh = ArchiveSearch()
            #expect(search.matches(needle, in: archive, version: 1) == fresh.matches(needle, in: archive, version: 1), "\(needle)")
        }
    }

    /// A tab closed, retitled or removed while the search stands is found or gone.
    @Test func aChangedArchiveIsSearchedAgain() {
        var search = ArchiveSearch()
        #expect(search.matches("sw", in: archive, version: 1).count == 3)
        let more = [entry("Swimming", "https://pool.example")] + archive
        #expect(titles(search.matches("swi", in: more, version: 2)) == ["Swimming", "Swift Forums", "News"])
        var renamed = more
        renamed[0] = entry("Running", "https://track.example")
        #expect(titles(search.matches("swi", in: renamed, version: 3)) == ["Swift Forums", "News"])
        search.end()
        #expect(titles(search.matches("run", in: renamed, version: 3)) == ["Running"])
    }
}
