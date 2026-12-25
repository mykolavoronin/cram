import SwiftUI

/// Under a space's icon picker: Arc's nine bright theme colours (SpaceColorPresets.brand). A click puts the space's theme on
/// that colour, and with it the sidebar, the window round the page and the icon (SpaceIconTone). Edit Theme Color… has the
/// rest. Not in Arc, whose icon picker has no colours.
struct SpaceColorRow: View {
    let current: SpaceTheme
    let onPick: (String) -> Void
    @State private var picked: String?

    /// Nine 18 pt swatches, 9 pt apart.
    static let width: CGFloat = 9 * 18 + 8 * 9

    private var shown: String? { picked ?? (current.key?.count == 1 ? current.key?.first?.uppercased() : nil) }

    var body: some View {
        HStack(spacing: 9) {
            ForEach(Array(SpaceColorPresets.brand.enumerated()), id: \.element) { index, colour in
                Button {
                    picked = colour
                    onPick(colour)
                } label: {
                    Circle().fill(Color(hex: colour))
                        .overlay(Circle().strokeBorder(.black.opacity(SpaceColorPresets.rim.opacity), lineWidth: SpaceColorPresets.rim.width))
                        .frame(width: 18, height: 18)
                        .overlay {
                            if shown == colour { Circle().strokeBorder(.primary, lineWidth: 1.5).padding(-3.5) }
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("Space color \(index + 1)"))
                .accessibilityAddTraits(shown == colour ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}
