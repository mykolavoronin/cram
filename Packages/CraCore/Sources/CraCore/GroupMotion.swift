import CoreGraphics
import Foundation

/// How a group or folder on cards opens, closes and takes a tab (after the mockup Elena picked on 25 Dec 2026; Arc's
/// folders, off cards, keep Arc's timing). Its rows, its card and its glyph share one clock, or the card trails its rows
/// (#1477), so they move on a curve rather than on a spring each.
public enum GroupMotion {
    /// `Design.Motion.settle` as a curve, its last hundredth cut off.
    public static let duration: TimeInterval = 0.38
    public static let curve: [Double] = [0.3, 0.25, 0.2, 1]
    /// The rows of a closing group, and a card inside it, are gone in this time, before the rows below come over them.
    public static let foldFade: TimeInterval = 0.14
    /// A closed group a tab is dropped into opens its folder this long, then closes it over the tab.
    public static let gulp: TimeInterval = 0.16
    /// How much larger the icon of a group without a folder glyph is as it takes a tab; it springs back on `lively`.
    public static let bump: CGFloat = 1.25

    /// How far above its place the `index`th row of an opening group starts, and a closing group's ends: more for each
    /// row, up to a limit, so the group unrolls from its name instead of dropping in as one block.
    public static func unroll(_ index: Int) -> CGFloat { min(6 + 4 * CGFloat(max(0, index)), 26) }
}
