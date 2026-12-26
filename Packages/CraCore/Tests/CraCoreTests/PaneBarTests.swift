import CraCore
import Testing

/// The bar over each page's card, as Arc 1.177 draws it in a split with the toolbar on (#1829).
struct PaneBarTests {
    /// giladgd's recording looked like Arc's pane bars were about 34 pt; measured in Arc 1.177 itself they are 32,
    /// the same as the bar over a page shown alone, and the developer bar stays taller.
    @Test(.bug("https://github.com/crabrowser/cra/issues/1829"))
    func eachPaneBarIsArcs32Points() {
        #expect(PaneBar.height == 32)
        #expect(PaneBar.developerHeight == 40)
        #expect(PaneBar.developerHeight > PaneBar.height)
    }

    @Test func onlyThePaneInUseHasFullInk() {
        #expect(PaneBar.ink(inSplit: true, focused: false, hovered: false, addButton: true) == PaneBar.quietInk)
        #expect(PaneBar.ink(inSplit: true, focused: true, hovered: false, addButton: true) == 1)
        #expect(PaneBar.ink(inSplit: true, focused: false, hovered: true, addButton: true) == 1)
        #expect(PaneBar.ink(inSplit: false, focused: false, hovered: false, addButton: true) == 1)
        // Arc's bars keep their ink.
        #expect(PaneBar.ink(inSplit: true, focused: false, hovered: false, addButton: false) == 1)
    }

    @Test func aNarrowPaneFoldsItsButtonsIntoOne() {
        #expect(PaneBar.foldsEnd(width: 260, inSplit: true, addButton: true))
        #expect(!PaneBar.foldsEnd(width: 420, inSplit: true, addButton: true))
        #expect(!PaneBar.foldsEnd(width: 260, inSplit: false, addButton: true))
        #expect(!PaneBar.foldsEnd(width: 260, inSplit: true, addButton: false))
        func right(_ kind: ToolbarComposition.Kind, focused: Bool) -> [ToolbarComposition.Item] {
            ToolbarComposition(kind: kind, inSplit: true, sidebarVisible: true, focusedPane: focused, canGoBack: false, canGoForward: false,
                               isLoading: false, pinnedExtensions: [], addButton: true, foldsEnd: true).right
        }
        #expect(right(.normal, focused: true) == [.extensions, .add, .paneMenu])
        #expect(right(.normal, focused: false) == [.paneMenu])
        // An empty pane has nothing but its close button.
        #expect(right(.emptyPane, focused: true) == [.closePane])
    }
}
