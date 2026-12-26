import AppKit
import CoreSpotlight
import UniformTypeIdentifiers

/// Cra's tabs and spaces in macOS's Spotlight (SpotlightEntry says which). Written off the main thread a few seconds
/// after launch, then only what changed, three seconds after the sidebar does. A pick comes back through
/// AppDelegate+Handoff. The index stays on this Mac, and System Settings ▸ Spotlight turns Cra's results off.
@MainActor
final class SpotlightIndexer {
    /// Changes that come together (a drag, a page loading) go as one.
    static let delay: TimeInterval = 3
    private static let domain = "sidebar"

    private let store: SidebarStore
    /// nil in a test copy: it has the installed Cra's bundle ID, so it would write its tabs into the user's Spotlight.
    private let index: CSSearchableIndex?
    private(set) var indexed: [SpotlightEntry] = []
    private var writing: Task<Void, Never>?
    private var scheduled = false
    private var started = false
    private var lastKey: SidebarStore.DocumentKey?

    init(store: SidebarStore) {
        self.store = store
        let testCopy = ProcessInfo.processInfo.environment["CRA_DATA_DIR"]?.isEmpty == false || HitchMonitor.background
        index = testCopy || !CSSearchableIndex.isIndexingAvailable() ? nil : CSSearchableIndex.default()
        store.onChange.append { [weak self] in self?.schedule() }
        schedule()
    }

    private func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay) { [weak self] in
            self?.scheduled = false
            self?.update()
        }
    }

    func update() {
        let key = store.documentKey
        guard key != lastKey else { return }
        lastKey = key
        let entries = current()
        let changes = SpotlightEntry.changes(from: indexed, to: entries)
        let first = !started
        started = true
        indexed = entries
        guard let index, first || !changes.add.isEmpty || !changes.remove.isEmpty else { return }
        let gone = changes.remove.map(\.identifier)
        let before = writing
        writing = Task.detached(priority: .utility) {
            await before?.value
            do {
                // The last run's: a tab closed after its last write would stay findable.
                if first { try await index.deleteSearchableItems(withDomainIdentifiers: [Self.domain]) }
                if !gone.isEmpty { try await index.deleteSearchableItems(withIdentifiers: gone) }
                if !changes.add.isEmpty { try await index.indexSearchableItems(changes.add.map(Self.item)) }
            } catch {
                CraLog.note("spotlight: not indexed: \(error.localizedDescription)")
            }
        }
    }

    /// Every normal space and its tabs. Incognito and Blank Windows' spaces are left out.
    private func current() -> [SpotlightEntry] {
        SpotlightEntry.unique(store.orderedSpaces.filter { !store.isStandalone(space: $0.id) }.flatMap { space in
            [SpotlightEntry.space(space.id, title: space.title)].compactMap { $0 }
                + [space.favoritesContainerID, space.pinnedContainerID, space.todayContainerID].flatMap(store.tabs(under:)).compactMap {
                    SpotlightEntry.tab($0.id, title: $0.displayTitle, address: $0.tab?.url ?? "", space: space.title)
                }
        })
    }

    private nonisolated static func item(_ entry: SpotlightEntry) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: entry.url == nil ? .item : .url)
        attributes.title = entry.title
        attributes.contentDescription = entry.detail
        attributes.contentURL = entry.url
        attributes.keywords = entry.url?.host.map { [$0] }
        let item = CSSearchableItem(uniqueIdentifier: entry.target.identifier, domainIdentifier: domain, attributeSet: attributes)
        // It goes when its tab does, not after Spotlight's month.
        item.expirationDate = .distantFuture
        return item
    }

    /// cra://debug?spotlight=<label>.
    var readout: String { "\(indexed.count) entries: " + indexed.map { "\($0.title) (\($0.detail))" }.joined(separator: ", ") }
}
