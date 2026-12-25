import CoreGraphics
import Foundation

/// What was dragged in the sidebar going into its place when it is let go. AppKit takes the picture under the pointer away
/// and the row or favorite was simply there; now it goes the last bit from where the picture was, on the list's own timing
/// (SidebarListMotion), as Dia's does.
/// What changed its shape on the way, a tab let go among the favorites or a favorite in the list, grows a little into its
/// place on Quick instead. Asked for by Elena, 25 Dec 2026.
public enum SidebarDropLanding: Equatable, Sendable {
    /// From this far off its place, in points, y down.
    case travel(dx: CGFloat, dy: CGFloat)
    /// From this part of its size, about its middle.
    case grow(from: CGFloat)

    /// How `place` takes what was let go as `picture`, both in the same coordinates; nil when it is there at once: with
    /// Reduce Motion on, or when it was let go on its place.
    public static func of(picture: CGRect, place: CGRect, reduceMotion: Bool) -> SidebarDropLanding? {
        guard !reduceMotion, place.width > 0, place.height > 0, picture.width > 0, picture.height > 0 else { return nil }
        guard alike(picture.width, place.width), alike(picture.height, place.height) else { return .grow(from: startScale(place.size)) }
        let dx = picture.midX - place.midX, dy = picture.midY - place.midY
        return hypot(dx, dy) < 1 ? nil : .travel(dx: dx, dy: dy)
    }

    /// Where something of `size` grows from: a tile from 0.86 of it, and a wide row from close to its full width, so its
    /// ends don't sweep across the sidebar.
    public static func startScale(_ size: CGSize) -> CGFloat {
        1 - min(0.14, 10 / max(1, max(size.width, size.height)))
    }

    private static func alike(_ a: CGFloat, _ b: CGFloat) -> Bool { max(a, b) <= 1.6 * min(a, b) }
}
