import CraCore
import UIKit

/// A trackpad's or mouse's pointer over Cra's own controls (`MobilePointer.Hover`): UIKit's buttons have an effect of
/// their own to switch on, a `UIControl` none. Nothing on an iPhone, which has no pointer.
final class PointerHover: NSObject, UIPointerInteractionDelegate {
    private let hover: MobilePointer.Hover

    private init(_ hover: MobilePointer.Hover) { self.hover = hover }

    private static let all = Dictionary(uniqueKeysWithValues: MobilePointer.Hover.allCases.map { ($0, PointerHover($0)) })

    static func add(_ hover: MobilePointer.Hover, to views: UIView...) {
        for view in views {
            if let button = view as? UIButton {
                button.isPointerInteractionEnabled = true
            } else {
                view.addInteraction(UIPointerInteraction(delegate: all[hover]))
            }
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        guard let view = interaction.view, view.window != nil, view.alpha > 0.01,
              (view as? UIControl)?.isEnabled ?? true else { return nil }
        let preview = UITargetedPreview(view: view)
        switch hover {
        case .lift:
            return UIPointerStyle(effect: .lift(preview))
        case .tint:
            return UIPointerStyle(effect: .hover(preview, preferredTintMode: .overlay, prefersShadow: false, prefersScaledContent: false))
        }
    }
}
