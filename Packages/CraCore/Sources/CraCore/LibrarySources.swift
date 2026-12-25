/// What a Library page lists, so the page is built again only when that changes.
///
/// Every page followed everything the Library can show. A running download reports many times a second, and each report
/// built Archived Tabs again from the whole archive (up to 10,000 entries, ArchiveLimit) and walked Media's folders again.
public enum LibrarySource: CaseIterable, Sendable {
    case archive, finishedDownloads, runningDownloads, downloadPictures, media, easels, boosts
}

extension LibraryPage {
    public var sources: Set<LibrarySource> {
        switch self {
        // A picture just downloaded belongs in Media, so its folders are read again once a download is done.
        case .media: return [.media, .finishedDownloads]
        case .downloads: return [.finishedDownloads, .runningDownloads, .downloadPictures]
        case .easels: return [.easels]
        case .boosts: return [.boosts]
        case .spaces: return []
        case .archive: return [.archive]
        }
    }
}
