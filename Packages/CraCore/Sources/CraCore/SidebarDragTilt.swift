import CoreGraphics
import Foundation

/// A group's or folder's box as it follows the pointer on cards: a little larger than its row and leaning, as if picked
/// up by hand. After the group drag shown on arc.net (25 Dec 2026): 1.5° anticlockwise at 1.02 of its size. Tabs stay
/// level, as Dia's do.
public enum SidebarDragTilt {
    public static let degrees: CGFloat = 1.5
    public static let scale: CGFloat = 1.02

    /// Whether a drag leans: a folder's or group's on cards, and none with Reduce Motion on.
    public static func leans(folder: Bool, cards: Bool, reduceMotion: Bool) -> Bool { folder && cards && !reduceMotion }

    /// The frame that holds `frame` once it leans, about the same middle.
    public static func frame(_ frame: CGRect) -> CGRect {
        let a = degrees * .pi / 180
        let w = (frame.width * cos(a) + frame.height * sin(a)) * scale
        let h = (frame.width * sin(a) + frame.height * cos(a)) * scale
        return CGRect(x: frame.midX - w / 2, y: frame.midY - h / 2, width: w, height: h)
    }
}
