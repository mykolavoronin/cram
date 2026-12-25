import Foundation

/// The picture behind the welcome window's cover, steps and tour: calm, matte waves of light in the four colours of the
/// app's mark (Elena's choice, 25 Dec 2026). They rise once the opening's mark is whole, then drift slowly, and take the
/// colour picked in "Make it yours". The app draws them on the GPU (`LightWavesView`); every shape and colour is decided here.
///
/// The picture is measured in window heights: x is 0 in the middle and grows right, y is 0 at the bottom and grows up.
public enum LightWaves {
    public typealias RGB = SIMD3<Double>

    /// Seven waves, the farthest first.
    public static let count = 7

    // MARK: - Shape

    /// When the waves start to rise, as its sound lands, and how long that takes. The last one is up as the
    /// opening ends (`FirstLaunchIntro.length`).
    public static let riseStart = 3.72
    public static let riseLength = 1.45

    /// How far the waves have come up `t` seconds into the opening, 0 to 1.
    public static func reveal(at t: Double) -> Double {
        min(max((t - riseStart) / riseLength, 0), 1)
    }

    /// One wave at a moment: three slow sines added up, and the soft folds its light falls in. Phases stay within one
    /// turn, so they are exact in the GPU's single precision however long the window is open.
    public struct Layer: Equatable, Sendable {
        /// How far it has risen, 0 (below the window) to 1.
        public var up: Double
        /// The middle height of its crest.
        public var base: Double
        /// The first sine's frequency; the others' are the same for each wave.
        public var frequency: Double
        public var phases: SIMD3<Double>
        public var foldPhase: Double
    }

    public static let secondFrequency = 2.7
    public static let thirdFrequency = 0.9
    public static let amplitudes = SIMD3(0.062, 0.022, 0.020)
    public static let foldFrequency = 2.1
    /// The whole picture leans: up this much for each window height to the right.
    public static let slope = 0.16

    public static func layer(_ i: Int, reveal: Double, clock t: Double) -> Layer {
        let f = Double(i)
        let up = FirstLaunchIntro.ease(reveal * 1.75 - f * 0.11)
        func turn(_ v: Double) -> Double { v.truncatingRemainder(dividingBy: 2 * .pi) }
        return Layer(up: up, base: FirstLaunchIntro.lerp(-0.62, 0.50 - f * 0.092, up), frequency: 1.35 + f * 0.10,
                     phases: SIMD3(turn(f * 1.15 + t * 0.17), turn(-f * 0.8 + t * 0.12), turn(f * 2.1 - t * 0.11)),
                     foldPhase: turn(f * 1.7 + t * 0.13))
    }

    /// The height of a wave's crest at `x`.
    public static func crest(_ l: Layer, x: Double) -> Double {
        l.base + slope * x + amplitudes.x * sin(x * l.frequency + l.phases.x)
            + amplitudes.y * sin(x * secondFrequency + l.phases.y) + amplitudes.z * sin(x * thirdFrequency + l.phases.z)
    }

    // MARK: - The opening's dots

    /// How far a colour's glow on the picture has come in while it circles, 0 to 1. It comes in with the colour and
    /// goes with the opening's own light (`FirstLaunchIntro.Frame.stage`).
    public static func glow(_ k: Int, at t: Double) -> Double {
        FirstLaunchIntro.progress(t, from: FirstLaunchIntro.Beat.dots[k], for: 0.6)
    }

    // MARK: - Colour

    /// The mark's yellow, green, red and blue, in its strokes' order (brand/cra-segments.svg).
    public static let markColours = ["#f6c34a", "#4fbe7e", "#f0574f", "#3f6df5"]

    public struct Palette: Equatable, Sendable {
        /// The farthest wave first.
        public var layers: [RGB]
        public var sky: RGB
    }

    private static let white = RGB(1, 1, 1)
    private static let night = rgb("#0b0e18")
    private static let deep = RGB(0.05, 0.07, 0.22)

    /// The picture's colours: the mark's own, or shades of one picked colour ("#RRGGBB").
    public static func palette(colour: String? = nil, dark: Bool) -> Palette {
        guard let colour else {
            if dark {
                let far = ["#1a2140", "#26366f", "#3357c4"].map(rgb)
                let near = ["#3f6df5", "#f0574f", "#f6c34a", "#4fbe7e"].map { mix(rgb($0), night, 0.16) }
                return Palette(layers: far + near, sky: rgb("#0d1120"))
            }
            return Palette(layers: ["#fdeec4", "#f9d57f", "#f6c34a", "#f58d84", "#f0574f", "#3f6df5", "#4fbe7e"].map(rgb), sky: rgb("#fffdf8"))
        }
        let c = rgb(colour)
        var layers = [0.86, 0.66, 0.46, 0.24, 0.06].map { mix(c, white, $0) } + [0.12, 0.26].map { mix(c, deep, $0) }
        if dark { layers = zip(layers, [0.78, 0.64, 0.50, 0.34, 0.20, 0.30, 0.42]).map { mix($0, night, $1) } }
        return Palette(layers: layers, sky: dark ? mix(c, night, 0.90) : mix(c, white, 0.95))
    }

    /// Part way from one palette to the next, `dt` seconds on: a picked colour flows in over about a second.
    public static func eased(_ now: Palette, towards aim: Palette, dt: Double) -> Palette {
        let p = 1 - exp(-4 * dt)
        return Palette(layers: zip(now.layers, aim.layers).map { mix($0, $1, p) }, sky: mix(now.sky, aim.sky, p))
    }

    static func mix(_ a: RGB, _ b: RGB, _ p: Double) -> RGB { a + (b - a) * p }

    /// "#RRGGBB" as sRGB 0 to 1; black for anything else.
    public static func rgb(_ hex: String) -> RGB {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let v = UInt32(digits, radix: 16) else { return RGB(0, 0, 0) }
        return RGB(Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255)) / 255
    }
}
