import Foundation

/// Library ▸ Archived Tabs' search: the entries whose title or address holds the text (as SearchFold compares it), in the archive's order.
///
/// Each letter typed lowercased the title and the address of every entry, up to 10,000 (ArchiveLimit), on the main thread.
/// They are folded once per search now, and a letter added to the text looks only among the entries that held it.
public struct ArchiveSearch {
    private var version: Int?
    private var texts: [(title: String, url: String?, readable: String?)] = []
    private var last: (needle: String, hits: [Int])?

    public init() {}

    /// `text` is not empty. `version` is the archive's change count (SidebarStore.archiveVersion): the
    /// same number means the same entries.
    public mutating func matches(_ text: String, in archive: [ArchivedItem], version: Int) -> [ArchivedItem] {
        let needle = SearchFold.fold(text)
        if self.version != version || texts.count != archive.count {
            texts = archive.map { entry in
                let url = entry.item.tab?.url
                return (SearchFold.fold(entry.item.displayTitle), url?.lowercased(), url.map { SearchFold.fold(ChromePageAddress.readable($0)) })
            }
            self.version = version
            last = nil
        }
        let texts = texts
        let holds = { (i: Int) -> Bool in texts[i].title.contains(needle) || texts[i].url?.contains(needle) == true
            || texts[i].readable?.contains(needle) == true }
        let hits: [Int]
        if let last, needle.hasPrefix(last.needle) {
            hits = needle == last.needle ? last.hits : last.hits.filter(holds)
        } else {
            hits = texts.indices.filter(holds)
        }
        last = (needle, hits)
        return hits.map { archive[$0] }
    }

    /// The search field is empty: nothing is kept for it.
    public mutating func end() { self = ArchiveSearch() }
}
