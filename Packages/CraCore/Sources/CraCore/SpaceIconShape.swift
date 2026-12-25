import Foundation
import Observation

/// Settings ▸ Design ▸ Sidebar ▸ Space icons: the shapes the icons of `SpaceIconGlyph` are drawn in. Arc's are Ionicons as
/// they are; the rounder ones, Cra's own, are the same icons with softer corners (scripts/round-space-icons.py).
public enum SpaceIconShape: String, Codable, CaseIterable, Sendable {
    case arc, rounder

    public var title: String {
        switch self {
        case .arc: L10n.tr("Arc’s")
        case .rounder: L10n.tr("Rounder")
        }
    }

    /// The font in resources/fonts that has the shapes, each icon at the same character in both.
    public var font: String {
        switch self {
        case .arc: "Ionicons"
        case .rounder: "IoniconsRounded"
        }
    }
}

/// The shapes space icons are drawn in now. The Mac sets it from its settings and the iPhone from the Mac's, and whatever
/// draws an icon while it is observed (a view's body, a sidebar's sync) draws it again when it changes. Main thread only.
@Observable
public final class SpaceIconLook {
    nonisolated(unsafe) public static let shared = SpaceIconLook()

    public private(set) var shape = SpaceIconShape.arc

    public init() {}

    /// Settings change for many reasons: only another shape redraws anything.
    public func show(_ shape: SpaceIconShape) {
        if self.shape != shape { self.shape = shape }
    }
}
