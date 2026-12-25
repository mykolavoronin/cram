import CoreGraphics

/// The ⌘T bar's corners. It is the same box as the chat's field and the home page's (`Design.Radius.field`, Elena, 25 Dec 2026);
/// Arc 1.175's were 12. The address panel, the developer bar and the Little Window's card have shapes of their own.
public enum CommandBarShape {
    /// The rows stand this far in from the bar's sides.
    public static let rowInset: CGFloat = 10

    /// The bar in the middle of the window is a field all round. Hanging from the toolbar, it is Arc's: 10 at the top, 12 below.
    public static func corners(attached: Bool) -> (top: CGFloat, bottom: CGFloat) {
        attached ? (10, 12) : (Design.Radius.field, Design.Radius.field)
    }

    /// The fill of the selected row: parallel to the field's corner where it stands in one, Arc's 6 in the bar's other shapes.
    public static func rowCorner(field: Bool) -> CGFloat {
        field ? Design.Radius.concentric(outer: Design.Radius.field, inset: rowInset) : 6
    }
}
