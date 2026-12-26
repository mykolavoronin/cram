import CraCore
import Foundation
import Testing

/// The picture behind the welcome window: seven matte waves in the mark's colours (Elena, 25 Dec 2026).
struct LightWavesTests {
    @Test func theWavesRiseAfterTheMarkIsWholeAndAreUpWhenTheOpeningEnds() {
        // Nothing before the mark is whole.
        #expect(LightWaves.riseStart > FirstLaunchIntro.Beat.curl.upperBound)
        #expect(LightWaves.reveal(at: 3.7) == 0)
        for i in 0..<LightWaves.count {
            let start = LightWaves.layer(i, reveal: 0, clock: 1)
            #expect(start.up == 0)
            // Below the window's bottom, wherever it is on the slope of a 928 × 544 window.
            for x in stride(from: -0.86, through: 0.86, by: 0.05) { #expect(LightWaves.crest(start, x: x) < 0) }
            #expect(LightWaves.layer(i, reveal: LightWaves.reveal(at: FirstLaunchIntro.length), clock: 1).up == 1)
        }
        // The farthest comes up first.
        let half = (0..<LightWaves.count).map { LightWaves.layer($0, reveal: 0.4, clock: 1).up }
        #expect(half == half.sorted(by: >) && half.first! > half.last!)
        #expect(FirstLaunchIntro.frame(at: 3).waves == 0 && FirstLaunchIntro.frame(at: FirstLaunchIntro.length).waves == 1)
    }

    @Test func escapeBringsTheWavesUpAtOnce() {
        #expect(FirstLaunchIntro.frame(at: 1.2, skippedAt: 1).waves > 0)
        #expect(FirstLaunchIntro.frame(at: 1 + FirstLaunchIntro.skipFade, skippedAt: 1).waves == 1)
    }

    @Test func theCoversWordsStandClearOfTheNearWaves() {
        // The greeting's lines are over the sky and the two palest waves; the mark is over the sky.
        for clock in stride(from: 0.0, to: 400, by: 7) {
            let mark = 1 - Double(FirstLaunchIntro.coverMark.maxY) / 544
            #expect(LightWaves.crest(LightWaves.layer(0, reveal: 1, clock: clock), x: 0) < mark)
            let words = 1 - Double(WelcomeLook.helloTop + WelcomeLook.hello * 1.2) / 544
            #expect(LightWaves.crest(LightWaves.layer(2, reveal: 1, clock: clock), x: 0) < words)
        }
    }

    @Test func theyDriftSlowlyAndPhasesStaySmall() {
        for i in 0..<LightWaves.count {
            let day = LightWaves.layer(i, reveal: 1, clock: 86_400)
            #expect([day.phases.x, day.phases.y, day.phases.z, day.foldPhase].allSatisfy { abs($0) <= 2 * .pi })
            // Calm: a crest moves less than 3 % of the window in a second.
            let a = LightWaves.crest(LightWaves.layer(i, reveal: 1, clock: 10), x: 0.3)
            let b = LightWaves.crest(LightWaves.layer(i, reveal: 1, clock: 11), x: 0.3)
            #expect(abs(a - b) < 0.03)
        }
    }

    @Test func eachDotGlowsAsItComesIn() {
        for (k, at) in FirstLaunchIntro.Beat.dots.enumerated() {
            #expect(LightWaves.glow(k, at: at) == 0 && LightWaves.glow(k, at: at + 0.6) == 1)
        }
    }

    @Test func thePictureIsTheMarksColoursOrShadesOfThePickedOne() {
        let own = LightWaves.palette(dark: false)
        #expect(own.layers.count == LightWaves.count)
        for hex in LightWaves.markColours { #expect(own.layers.contains(LightWaves.rgb(hex))) }
        let blue = LightWaves.palette(colour: "#3f6df5", dark: false)
        #expect(blue.layers.count == LightWaves.count)
        // Farther is paler by day and darker by night.
        func light(_ c: LightWaves.RGB) -> Double { c.x * 0.3 + c.y * 0.59 + c.z * 0.11 }
        #expect(blue.layers.map(light) == blue.layers.map(light).sorted(by: >))
        let night = LightWaves.palette(colour: "#3f6df5", dark: true)
        #expect(light(night.layers[0]) < light(night.layers[4]) && light(night.sky) < 0.1)
        for p in [own, blue, night, LightWaves.palette(dark: true)] {
            #expect((p.layers + [p.sky]).allSatisfy { $0.min() >= 0 && $0.max() <= 1 })
        }
    }

    @Test func aPickedColourFlowsIn() {
        let from = LightWaves.palette(dark: false), to = LightWaves.palette(colour: "#f0574f", dark: false)
        #expect(LightWaves.eased(from, towards: to, dt: 0) == from)
        let late = LightWaves.eased(from, towards: to, dt: 3)
        #expect(zip(late.layers, to.layers).allSatisfy { ($0 - $1).max() < 0.01 })
        #expect(LightWaves.rgb("nonsense") == .zero)
    }
}
