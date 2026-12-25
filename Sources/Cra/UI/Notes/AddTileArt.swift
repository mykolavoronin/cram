import AppKit

/// The picture in each tile of Add's menu, 42 by 34 pt: the one place that says what a tile looks like, for the Add menu
/// and the command bar. `isGlyph`: drawn in the menu's ink instead of its own colors.
@MainActor
enum AddTileArt {
    static func picture(_ item: AddPaneMenu.Item) -> (image: NSImage?, isGlyph: Bool) {
        let symbol = switch item {
        case .page, .tab: "globe"
        case .chat: "bubble.left.fill"
        case .newNote, .note: Note.symbol
        case .schedule: "clock.arrow.circlepath"
        case .autopilot: "cursorarrow.rays"
        case .newEasel: "scribble.variable"
        }
        return (SidebarSymbols.image(symbol, size: 26, weight: .regular), true)
    }
}
