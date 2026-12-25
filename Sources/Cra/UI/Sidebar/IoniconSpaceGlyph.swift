import AppKit
import CoreText
import SwiftUI

/// Space icons drawn from the Ionicons font, which Arc draws them from (#944): SpaceIconGlyph says which. A space stores an
/// SF Symbol's name, which older Cra shows. SpaceIconLook says whether they are Arc's shapes or the rounder ones.
enum IoniconSpaceGlyph {
    /// Drawn and read on the main thread, as every space icon is.
    nonisolated(unsafe) private static var cache: [String: NSImage] = [:]
    nonisolated(unsafe) private static var fonts: [SpaceIconShape: CGFont] = [:]

    private static func font(_ shape: SpaceIconShape) -> CGFont? {
        if let loaded = fonts[shape] { return loaded }
        guard let url = Bundle.main.url(forResource: shape.font, withExtension: "ttf", subdirectory: "fonts"),
              let provider = CGDataProvider(url: url as CFURL), let font = CGFont(provider) else { return nil }
        fonts[shape] = font
        return font
    }

    /// The glyph for a stored space symbol as a template image the height an SF Symbol of `pointSize` takes; nil
    /// when Ionicons has none and the SF Symbol itself is drawn.
    static func image(forSymbol name: String, pointSize: CGFloat, shape: SpaceIconShape = SpaceIconLook.shared.shape) -> NSImage? {
        guard let (arc, character) = SpaceIconGlyph.ionicon(forSymbol: name), let cgFont = font(shape) else { return nil }
        let key = "\(arc)@\(pointSize) \(shape.rawValue)"
        if let hit = cache[key] { return hit }
        // Ionicons fill their em square; an SF Symbol at `pointSize` is about 1.2 times as tall.
        let side = ceil(pointSize * 1.2)
        let font = CTFontCreateWithGraphicsFont(cgFont, side, nil, nil) as NSFont
        let text = NSAttributedString(string: character, attributes: [.font: font, .foregroundColor: NSColor.black])
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let size = text.size()
            text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = arc
        cache[key] = image
        return image
    }
}

/// A space's Icon-tab glyph in SwiftUI: the Ionicons one, else the SF Symbol (#944).
struct SpaceSymbolImage: View {
    let name: String
    let size: CGFloat
    var weight: Font.Weight = .regular
    /// Nil draws the shapes picked in Settings.
    var shape: SpaceIconShape?

    var body: some View {
        if let image = IoniconSpaceGlyph.image(forSymbol: name, pointSize: size, shape: shape ?? SpaceIconLook.shared.shape) {
            Image(nsImage: image).renderingMode(.template)
        } else {
            Image(systemName: name).font(.system(size: size, weight: weight))
        }
    }
}
