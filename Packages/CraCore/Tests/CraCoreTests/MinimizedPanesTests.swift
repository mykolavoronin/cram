import CraCore
import Foundation
import Testing

/// Panes shrunk to a picture beside Add.
struct MinimizedPanesTests {
    private let a = UUID(), b = UUID(), c = UUID()
    private var panes: [UUID] { [a, b, c] }

    @Test func aShrunkPaneLeavesTheScreenAndStaysInTheSplit() {
        var split = SplitData()
        #expect(split.minimize(b, panes: panes, selected: a) == a)
        #expect(split.shownPanes(panes, selected: a) == [a, c])
        #expect(split.minimizedPanes(panes, selected: a) == [b])
        split.restore(b)
        #expect(split.shownPanes(panes, selected: a) == panes)
        #expect(split.minimized == nil)
    }

    @Test func theOpenPaneHandsTheFocusToItsNeighbour() {
        var split = SplitData()
        #expect(split.minimize(a, panes: panes, selected: a) == b)
        #expect(split.minimize(c, panes: panes, selected: c) == b)
        #expect(split.minimizedPanes(panes, selected: b) == [a, c])
    }

    @Test func theLastPaneOnScreenStays() {
        var split = SplitData()
        #expect(split.minimize(a, panes: [a, b], selected: a) == b)
        #expect(split.minimize(b, panes: [a, b], selected: b) == nil)
        #expect(split.minimize(a, panes: [a, b], selected: b) == nil)
        #expect(split.shownPanes([a, b], selected: b) == [b])
        #expect(split.minimize(a, panes: [a], selected: a) == nil)
    }

    /// Another window can have a shrunk pane open: it shows there.
    @Test func theOpenPaneAlwaysShows() {
        var split = SplitData()
        _ = split.minimize(b, panes: panes, selected: a)
        #expect(split.shownPanes(panes, selected: b) == panes)
        #expect(split.minimizedPanes(panes, selected: b).isEmpty)
    }

    @Test func aPaneThatLeftTheSplitHasNoPicture() {
        var split = SplitData()
        _ = split.minimize(b, panes: panes, selected: a)
        #expect(split.minimizedPanes([a, c], selected: a).isEmpty)
        _ = split.minimize(c, panes: [a, c], selected: a)
        #expect(split.minimized == [c])
    }

    @Test func aShrunkPaneComesBackAtItsSize() throws {
        var split = SplitData()
        split.widthFactors = [a: 0.25, b: 0.5, c: 0.25]
        _ = split.minimize(b, panes: panes, selected: a)
        let kept = split.widthFactors(resized: [a: 0.8, c: 0.2], panes: panes)
        #expect(kept[b] == 0.5)
        #expect(abs(try #require(kept[a]) - 0.4) < 0.0001 && abs(try #require(kept[c]) - 0.1) < 0.0001)
        #expect(split.widthFactors(resized: [a: 0.5, b: 0.3, c: 0.2], panes: panes) == [a: 0.5, b: 0.3, c: 0.2])
    }

    @Test func itIsKeptAndOlderFilesHaveNone() throws {
        var split = SplitData()
        #expect(!String(decoding: try JSONEncoder().encode(split), as: UTF8.self).contains("minimized"))
        _ = split.minimize(b, panes: panes, selected: a)
        #expect(try JSONDecoder().decode(SplitData.self, from: JSONEncoder().encode(split)).minimized == [b])
        #expect(try JSONDecoder().decode(SplitData.self, from: Data("{}".utf8)).minimized == nil)
    }

    // MARK: The bar

    private func bar(split: Bool, focused: Bool = true, add: Bool = true, pictures: [UUID] = []) -> [ToolbarComposition.Item] {
        ToolbarComposition(kind: .normal, inSplit: split, sidebarVisible: true, focusedPane: focused, canGoBack: false, canGoForward: false,
                           isLoading: false, pinnedExtensions: [], addButton: add, minimized: pictures).right
    }

    @Test func thePicturesStandBeforeAdd() {
        #expect(bar(split: false, pictures: [a, b]) == [.extensions, .minimizedPane(a), .minimizedPane(b), .add])
        #expect(bar(split: true, pictures: [a]) == [.extensions, .minimizedPane(a), .add, .splitOptions, .minimizePane, .closePane])
        // Without the Add button none is shrunk any more, and one that is can still come back.
        #expect(bar(split: false, add: false, pictures: [a]) == [.extensions, .minimizedPane(a), .addSplit])
        #expect(bar(split: true, add: false) == [.extensions, .splitOptions, .closePane])
        // A bar at rest keeps its picture.
        #expect(bar(split: true, focused: false, pictures: [a]) == [.minimizedPane(a), .closePane])
    }
}
