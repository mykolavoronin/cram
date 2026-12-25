import CoreGraphics
import Foundation

/// The drawn pictures of Cra's parts, for the tiles of the bar and of Add: loose ink with the colour printed a little off it.
/// Drawn for Cra by `scripts/draw-part-icons.py`, which writes `PartIconPaths.swift`; the picture is layers of one colour each,
/// so a space's colour runs through it and its parts can move.
public enum PartIcon: String, CaseIterable, Sendable {
    case page, chat, note, `repeat`, task, easel, add

    /// The grid the drawing is on, y down.
    public static let grid = 64.0
    /// The one-colour version's grid: a stroke of `glyphStroke` with round ends and joins.
    public static let glyphGrid = 16.0
    public static let glyphStroke = 1.5

    /// What colour a layer takes from the space.
    public enum Role: String, CaseIterable, Sendable {
        /// The outline, and what is written on paper.
        case ink
        /// Ink that stands on the menu itself (a leg, an aerial), so it is light on a dark one.
        case line
        case paper
        case main, soft, deep
        /// The second colour: amber, or teal in a space that is already warm.
        case pop
        /// What is drawn on `main`.
        case onmain
    }

    public struct Layer: Sendable {
        public let role: Role
        public let path: String
    }

    /// Layers that move together, about `pivot`.
    public struct Part: Sendable {
        public let name: String
        public let pivot: CGPoint
        public let layers: [Layer]
    }

    /// Bottom to top.
    public var parts: [Part] { Self.drawn[self] ?? [] }
    /// The one-colour version for sidebar rows, as an open path to stroke.
    public var glyph: String { Self.glyphs[self] ?? "" }

    // MARK: Colours

    /// `role`'s colour in a space of `accent`, on a light or a dark menu.
    public static func colour(_ role: Role, accent: RGB, dark: Bool) -> RGB {
        let ink = RGB(0.149, 0.137, 0.169), paper = RGB(1, 0.992, 0.969)
        switch role {
        case .ink: return dark ? RGB(0.106, 0.098, 0.122) : ink
        case .line: return dark ? RGB(0.922, 0.906, 0.875) : ink
        case .paper: return dark ? RGB(0.937, 0.922, 0.890) : paper
        case .main: return accent
        case .soft: return paper.mixed(with: accent, 0.26)
        case .deep: return ink.mixed(with: accent, 0.55)
        case .pop: return isWarm(accent) ? RGB(0.455, 0.773, 0.741) : RGB(0.957, 0.741, 0.271)
        case .onmain: return MobileSpaces.contrast(accent, paper) < 2.2 ? ink : paper
        }
    }

    /// Orange to yellow, where the amber would vanish into the space's own colour.
    static func isWarm(_ c: RGB) -> Bool {
        let (h, _, _) = SpaceTheme.hsb(c.r, c.g, c.b)
        let chroma = max(c.r, c.g, c.b) - min(c.r, c.g, c.b)
        return chroma >= 0.12 && (10.0...75.0).contains(h * 360)
    }

    // MARK: Paths

    /// A path of absolute M, L, Q, C and Z, as the script writes them; nil for anything else.
    public static func cgPath(_ d: String) -> CGPath? {
        let path = CGMutablePath()
        let scanner = Scanner(string: d)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n")
        func point() -> CGPoint? {
            guard let x = scanner.scanDouble(), let y = scanner.scanDouble() else { return nil }
            return CGPoint(x: x, y: y)
        }
        var command: Character?
        while !scanner.isAtEnd {
            if let next = scanner.scanCharacters(from: CharacterSet(charactersIn: "MLQCZ")) {
                // "ZM" comes as one run.
                for c in next.dropLast() {
                    guard c == "Z" else { return nil }
                    path.closeSubpath()
                }
                command = next.last
                if command == "Z" { path.closeSubpath(); command = nil; continue }
            }
            switch command {
            case "M":
                guard let p = point() else { return nil }
                path.move(to: p)
                command = "L"
            case "L":
                guard !path.isEmpty, let p = point() else { return nil }
                path.addLine(to: p)
            case "Q":
                guard !path.isEmpty, let c = point(), let p = point() else { return nil }
                path.addQuadCurve(to: p, control: c)
            case "C":
                guard !path.isEmpty, let a = point(), let b = point(), let p = point() else { return nil }
                path.addCurve(to: p, control1: a, control2: b)
            default: return nil
            }
        }
        return path.isEmpty ? nil : path
    }
}
