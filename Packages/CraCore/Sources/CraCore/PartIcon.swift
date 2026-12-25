import CoreGraphics
import Foundation

/// The drawn pictures of Cra's parts, for the tiles of the bar and of Add: small models of real things, cut out like
/// stickers, in the space's own colour. `scripts/draw-part-icons.js` draws them and writes `PartIconArt.swift`: SVG with
/// its colours left open, in parts from bottom to top so that they can move.
public enum PartIcon: String, CaseIterable, Sendable {
    case page, chat, note, `repeat`, task, easel, add

    /// The board a picture is drawn on, in points at the size of a tile's picture, y down.
    public static let board = CGSize(width: 60, height: 48)

    public struct Part: Sendable {
        public let name: String
        /// It is a sticker of its own: a tight shadow and a soft one fall from it.
        public let casts: Bool
        /// What it turns and grows about.
        public let pivot: CGPoint
        let body: String
    }

    public var parts: [Part] { Self.drawn[self] ?? [] }

    /// `part` as an SVG document of `board`'s size, in a space of `accent`.
    public func svg(_ part: Part, accent: RGB) -> String {
        var body = part.body
        for tone in Tone.allCases {
            body = body.replacingOccurrences(of: "{\(tone.rawValue)}", with: Self.hex(Self.colour(tone, accent: accent)))
        }
        return #"<svg xmlns="http://www.w3.org/2000/svg" width="60" height="48" viewBox="0 0 60 48">"# + body + "</svg>"
    }

    /// The one-colour version for sidebar rows, 16 x 16, in black for a template image.
    public var glyphSVG: String {
        #"<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><path d=""# + (Self.glyphs[self] ?? "")
            + ##"" fill="none" stroke="#000000" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>"##
    }

    // MARK: Colours

    enum Tone: String, CaseIterable {
        case hi, main, lo, pale, pale2, deep, deeper, onmain
    }

    static func colour(_ tone: Tone, accent: RGB) -> RGB {
        let main = body(accent)
        switch tone {
        case .main: return main
        case .hi: return mixed(main, 0.91, RGB(1, 1, 1))
        case .lo: return mixed(main, 0.95, RGB(0.2275, 0.1333, 0))
        case .pale: return mixed(main, 0.30, RGB(1, 0.9922, 0.9725))
        case .pale2: return mixed(main, 0.42, RGB(0.9608, 0.9373, 0.9020))
        case .deep: return mixed(main, 0.50, RGB(0.1373, 0.1020, 0.0627))
        case .deeper: return mixed(main, 0.28, RGB(0.1098, 0.0902, 0.0706))
        case .onmain: return MobileSpaces.contrast(main, .white) < 1.6 ? RGB(0.1725, 0.1608, 0.1490) : .white
        }
    }

    /// A space so pale that its icons would sink into their white edge gets a little more body.
    static func body(_ accent: RGB) -> RGB {
        for step in 0..<30 {
            let c = accent.mixed(with: RGB(0.5412, 0.4353, 0.3451), Double(step) * 0.02)
            if MobileSpaces.contrast(c, .white) >= 1.38 { return c }
        }
        return accent
    }

    /// `share` of `a`, the rest `b`, mixed in Oklab as CSS's color-mix does, so the tones keep the colour's hue.
    static func mixed(_ a: RGB, _ share: Double, _ b: RGB) -> RGB {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func coded(_ c: Double) -> Double {
            let c = min(1, max(0, c))
            return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
        }
        // The cube roots of the cone responses mix as Oklab does: Oklab is a linear map of them.
        func cones(_ c: RGB) -> [Double] {
            let r = linear(c.r), g = linear(c.g), b = linear(c.b)
            return [cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b),
                    cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b),
                    cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)]
        }
        let v = zip(cones(a), cones(b)).map { pow($0 * share + $1 * (1 - share), 3) }
        return RGB(coded(4.0767416621 * v[0] - 3.3077115913 * v[1] + 0.2309699292 * v[2]),
                   coded(-1.2684380046 * v[0] + 2.6097574011 * v[1] - 0.3413193965 * v[2]),
                   coded(-0.0041960863 * v[0] - 0.7034186147 * v[1] + 1.7076147010 * v[2]))
    }

    static func hex(_ c: RGB) -> String {
        let v = [c.r, c.g, c.b].map { Int((min(1, max(0, $0)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", v[0], v[1], v[2])
    }
}
