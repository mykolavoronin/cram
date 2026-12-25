import CoreGraphics
import Foundation

/// A divider dragged on past what the pane before it can give (after Dia's, Elena's recording of 25 Dec 2026; in Arc the
/// divider stops there). The pane stands at its minimum while the pointer crosses it, and folds to its picture beside Add
/// once the pointer is on its far side; the dragged pane takes its room, and the drag goes on with the pane after it. Back
/// where the minimum has room again, still in the same drag, it unfolds in its place.
///
/// For panes in one row or column. In stacks and grids the divider stops at the minimum.
public struct SplitDividerDrag: Equatable, Sendable {
    /// Side by side with the Add button on, Dia's smallest pane: 183 px of 1.025 pt with dividers of 4 px, against Arc's 220 pt.
    public static let minimumPaneLength: CGFloat = 180

    public enum Change: Equatable, Sendable { case fold(UUID), unfold(UUID) }

    /// The panes on screen while so many of them are folded.
    private struct Level: Equatable, Sendable {
        var ids: [UUID]
        /// Their lengths where this level began.
        var lengths: [UUID: CGFloat]
        /// The divider in hand; nil once the dragged pane has none left on that side.
        var divider: Int?
        /// The pointer's travel where it began.
        var origin: CGFloat
    }

    private let orientation: SplitOrientation
    private let size: CGSize
    private let gap: CGFloat, minimum: CGFloat
    private var levels: [Level]
    /// Which way the panes fold: 1 for those after the divider, -1 for those before it, 0 while none has.
    private var way: CGFloat = 0
    /// The panes this drag folded, the last one at the end.
    public private(set) var folded: [UUID] = []

    /// nil when `layout` has no divider `index`.
    public init?(layout: SplitPaneLayout, index: Int) {
        let ids = layout.panes.map(\.id)
        guard index >= 0, index + 1 < ids.count else { return nil }
        orientation = layout.orientation
        size = layout.containerSize
        gap = layout.gap
        minimum = layout.minimumPaneLength
        let factors = layout.compute().factors, room = Self.room(layout.orientation, layout.containerSize, layout.gap, ids.count)
        levels = [Level(ids: ids, lengths: factors.mapValues { $0 * room }, divider: index, origin: 0)]
    }

    private static func room(_ orientation: SplitOrientation, _ size: CGSize, _ gap: CGFloat, _ count: Int) -> CGFloat {
        max(1, (orientation == .horizontal ? size.width : size.height) - gap * CGFloat(count - 1))
    }

    private func layout(_ level: Level) -> SplitPaneLayout {
        var layout = SplitPaneLayout(panes: level.ids.map { .init(id: $0, factor: level.lengths[$0] ?? 0) }, orientation: orientation, containerSize: size)
        layout.gap = gap
        layout.minimumPaneLength = minimum
        return layout
    }

    /// The panes on screen, in order.
    public var shown: [UUID] { levels.last?.ids ?? [] }

    /// The divider in hand among those on screen, nil while the dragged pane has none on that side.
    public var divider: Int? { levels.last?.divider }

    /// The pane that folds next if the pointer goes on by `delta`, once it is down at its minimum: its picture can be taken.
    public func nears(_ delta: CGFloat) -> UUID? {
        guard let level = levels.last, let divider = level.divider else { return nil }
        let travel = delta - level.origin, going: CGFloat = way != 0 ? way : travel < 0 ? -1 : 1
        let next = level.ids[going > 0 ? divider + 1 : divider]
        return going * travel >= (level.lengths[next] ?? 0) - minimum ? next : nil
    }

    /// The pointer is `delta` from where the drag began: the one pane that folds or unfolds now, nil when none does. A quick
    /// drag can pass several, so ask again until it says nil.
    public mutating func move(to delta: CGFloat) -> Change? {
        guard let level = levels.last else { return nil }
        // Back over the folded pane's place: it unfolds where its minimum fits again.
        if let last = folded.last, levels.count > 1 {
            let before = levels[levels.count - 2]
            if way * (delta - before.origin) <= max(0, (before.lengths[last] ?? 0) - minimum) {
                levels.removeLast()
                folded.removeLast()
                if folded.isEmpty { way = 0 }
                return .unfold(last)
            }
        }
        guard let divider = level.divider else { return nil }
        let travel = delta - level.origin, going: CGFloat = travel < 0 ? -1 : 1
        guard way == 0 || way == going else { return nil }
        let next = level.ids[going > 0 ? divider + 1 : divider], dragged = level.ids[going > 0 ? divider : divider + 1]
        let past = (level.lengths[next] ?? 0) + gap
        guard abs(travel) >= past else { return nil }
        var after = level
        after.ids.removeAll { $0 == next }
        after.lengths[next] = nil
        after.lengths[dragged, default: 0] += past
        let place = after.ids.firstIndex(of: dragged) ?? 0
        after.divider = going > 0 ? (place + 1 < after.ids.count ? place : nil) : (place > 0 ? place - 1 : nil)
        after.origin = level.origin + going * past
        levels.append(after)
        folded.append(next)
        way = going
        return .fold(next)
    }

    /// The shares of the panes on screen with the pointer at `delta`, after `move(to:)`, and whether the two beside the divider
    /// just met in the middle.
    public func factors(at delta: CGFloat) -> (factors: [UUID: CGFloat], snapped: Bool) {
        guard let level = levels.last else { return ([:], false) }
        let layout = layout(level)
        guard let divider = level.divider else { return (layout.compute().factors, false) }
        // Back over a folded pane's place the others keep still until it unfolds.
        let travel = way == 0 ? delta - level.origin : way * max(0, way * (delta - level.origin))
        return layout.dragging(dividerAfter: divider, by: travel, snapDistance: way == 0 ? SplitPaneLayout.Constants.snapDistance : 0)
    }
}
