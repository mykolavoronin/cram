import CraCore
import Testing

/// Which changes build a Library page again.
struct LibrarySourcesTests {
    /// A running download reports many times a second: Archived Tabs, up to 10,000 rows, was built again at each one, and
    /// Media walked its folders again.
    @Test func onlyDownloadsFollowsARunningDownload() {
        #expect(LibraryPage.allCases.filter { $0.sources.contains(.runningDownloads) } == [.downloads])
        #expect(LibraryPage.allCases.filter { $0.sources.contains(.downloadPictures) } == [.downloads])
    }

    @Test func archivedTabsFollowsTheArchiveAlone() {
        #expect(LibraryPage.archive.sources == [.archive])
        #expect(LibraryPage.allCases.filter { $0.sources.contains(.archive) } == [.archive])
    }

    /// Each page still follows what it lists, and a picture just downloaded comes into Media.
    @Test func everyPageFollowsWhatItLists() {
        #expect(LibraryPage.media.sources == [.media, .finishedDownloads])
        #expect(LibraryPage.downloads.sources.isSuperset(of: [.finishedDownloads, .runningDownloads]))
        #expect(LibraryPage.easels.sources == [.easels])
        #expect(LibraryPage.boosts.sources == [.boosts])
        #expect(Set(LibraryPage.allCases.flatMap(\.sources)) == Set(LibrarySource.allCases), "nothing the Library shows goes unfollowed")
    }
}
