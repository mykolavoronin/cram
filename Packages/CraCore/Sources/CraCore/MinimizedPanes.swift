import CoreGraphics
import Foundation

/// Panes of a split shrunk to a small picture beside the toolbar's Add (after Dia's; not in Arc). They stay the split's
/// panes and keep their pages; a click on the picture, or on the pane in the sidebar, brings one back.
extension SplitData {
    /// The split's `panes` on screen while `selected` is open. The open pane always shows, whatever its mark.
    public func shownPanes(_ panes: [UUID], selected: UUID) -> [UUID] {
        guard let minimized, !minimized.isEmpty else { return panes }
        return panes.filter { $0 == selected || !minimized.contains($0) }
    }

    /// The panes to show as pictures, the one shrunk last at the end.
    public func minimizedPanes(_ panes: [UUID], selected: UUID) -> [UUID] {
        (minimized ?? []).filter { $0 != selected && panes.contains($0) }
    }

    /// Shrinks `pane` and answers the pane to open now: `selected` if it still shows, else the one after `pane`, or the one
    /// before at the end. nil, and nothing shrinks, when it is the only one on screen.
    public mutating func minimize(_ pane: UUID, panes: [UUID], selected: UUID) -> UUID? {
        let shown = shownPanes(panes, selected: selected)
        guard shown.count > 1, let place = shown.firstIndex(of: pane) else { return nil }
        minimized = (minimized ?? []).filter { $0 != pane && panes.contains($0) } + [pane]
        guard pane == selected else { return selected }
        return place + 1 < shown.count ? shown[place + 1] : shown[place - 1]
    }

    /// `pane` shows again, in its old place.
    public mutating func restore(_ pane: UUID) {
        guard let left = minimized?.filter({ $0 != pane }), left != minimized else { return }
        minimized = left.isEmpty ? nil : left
    }

    /// The sizes to keep after a divider drag among the panes on screen, whose shares `shown` add up to 1: a shrunk pane
    /// keeps the share it had, so it comes back at its size, and the others share the rest as dragged.
    public func widthFactors(resized shown: [UUID: Double], panes: [UUID]) -> [UUID: Double] {
        let away = panes.filter { shown[$0] == nil }
        guard !away.isEmpty else { return shown }
        let before = SplitPaneLayout.normalizedFactors(ids: panes, stored: widthFactors)
        let kept = Dictionary(uniqueKeysWithValues: away.map { ($0, Double(before[$0] ?? 0)) })
        let rest = max(0, 1 - kept.values.reduce(0, +))
        return shown.mapValues { $0 * rest }.merging(kept) { a, _ in a }
    }
}

/// How the picture of a shrunk pane looks and flies.
public enum PanePicture {
    /// The picture in the bar.
    public static let size = CGSize(width: 56, height: 22)
    public static let radius: CGFloat = 6
    /// What it is, a site's icon on a small card, over the picture's top left corner and this far past it.
    public static let badge: CGFloat = 14, overhang: CGFloat = 4
    /// The button: the picture and what of the badge is past it.
    public static let button = CGSize(width: size.width + overhang, height: size.height + overhang)
    /// The bar shows the ones folded last; the tab's card has them all.
    public static let inBar = 3
    /// The hairline round it, so a white page shows on a white bar.
    public static let edge: CGFloat = 0.18
    /// The flight ends when the settle spring is within a point of its place.
    public static let flight = 0.45
    /// How long a page may take to be photographed before the pane shrinks without it.
    public static let patience = 0.2
}
