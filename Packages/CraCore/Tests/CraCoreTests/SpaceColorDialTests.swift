import CraCore
import Foundation
import Testing

/// Space Color…'s swatches and knob (after the theme control on arc.net).
struct SpaceColorDialTests {
    private let blue = SpaceThemeVariants.theme(key: ["#3A88C4"], intensity: 0.5, noise: 0.3, appearance: "auto")

    @Test func aSwatchIsTheThemesOneColor() {
        for color in SpaceColorDial.colors {
            let theme = SpaceColorDial.picked(blue, color)
            #expect(SpaceColorDial.color(of: theme) == color)
            #expect(theme.key == [color] && theme.dark != nil)
            #expect(theme.noise == 0.3 && SpaceColorDial.step(of: theme) == SpaceColorDial.step(of: blue))
        }
        #expect(SpaceColorDial.colors == SpaceColorPresets.pages[0].colors)
        #expect(SpaceColorDial.color(of: SpaceThemeVariants.theme(key: ["#112233"], intensity: 1, noise: 0, appearance: "auto")) == nil)
    }

    /// Turning keeps the colors, a gradient's and its wheel too, and moves both halves of an Auto theme.
    @Test func turningOnlyChangesHowMuch() {
        let gradient = SpaceThemeVariants.theme(key: ["#F29BBB", "#EFB19B", "#EE9BEA"], intensity: 0.2, noise: 0.1, appearance: "auto", wheel: .analogous)
        let full = SpaceColorDial.turned(gradient, to: 11)
        #expect(full.intensity == 1 && full.dark?.intensity == 1)
        #expect(full.colors == gradient.colors && full.key == gradient.key && full.wheel == gradient.wheel && full.noise == gradient.noise)
        for step in 0...SpaceColorDial.last { #expect(SpaceColorDial.step(of: SpaceColorDial.turned(gradient, to: step)) == step) }
        #expect(SpaceColorDial.turned(blue, to: SpaceColorDial.step(of: blue)) == blue, "opening it and letting go changes nothing")
    }

    @Test func aColorlessSpaceTurnsUpInTheFirstColor() {
        let none = SpaceThemeVariants.theme(key: [], intensity: 0.5, noise: 0, appearance: "auto")
        #expect(SpaceColorDial.step(of: none) == 0 && SpaceColorDial.color(of: none) == nil)
        #expect(SpaceColorDial.turned(none, to: 0) == none)
        let up = SpaceColorDial.turned(none, to: 3)
        #expect(SpaceColorDial.color(of: up) == SpaceColorDial.colors[0] && SpaceColorDial.step(of: up) == 3)
        #expect(SpaceColorDial.step(of: SpaceColorDial.picked(none, SpaceColorDial.colors[1])) == SpaceColorDial.start)
        #expect(SpaceColorDial.step(of: SpaceColorDial.picked(SpaceColorDial.turned(blue, to: 0), SpaceColorDial.colors[1])) == SpaceColorDial.start)
    }

    @Test func thePointerFindsTheStepItsKnobShows() {
        for step in 0...SpaceColorDial.last {
            let a = SpaceColorDial.angle(step) * .pi / 180
            #expect(SpaceColorDial.step(x: 50 * sin(a), y: -50 * cos(a), from: step) == step)
        }
    }

    @Test func pastAnEndItStaysThere() {
        #expect(SpaceColorDial.step(x: 5, y: 50, from: 11) == 11 && SpaceColorDial.step(x: -5, y: 50, from: 11) == 11)
        #expect(SpaceColorDial.step(x: 5, y: 50, from: 0) == 0)
        #expect(SpaceColorDial.step(x: -36, y: 35, from: 11) == 11, "round the bottom to 0's side")
        #expect(SpaceColorDial.step(x: 1, y: 1, from: 4) == 4, "a press on the middle is no turn")
    }
}
