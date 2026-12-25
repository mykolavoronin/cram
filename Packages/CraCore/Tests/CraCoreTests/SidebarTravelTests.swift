import CraCore
import Foundation
import Testing

/// The sidebar in and out on the shared Settle spring (Elena, 25 Dec 2026).
struct SidebarTravelTests {
    static func frames(_ travel: SidebarTravel, from start: TimeInterval, hz: Double) -> [Double] {
        var t = travel, out: [Double] = [], frame = start
        while let p = t.progress(atFrame: frame, interval: 1 / hz) {
            out.append(p)
            frame += 1 / hz
        }
        return out
    }

    /// No frame jumps, it never goes past its place or back, and it stops there from next to it.
    @Test(arguments: [60.0, 120.0])
    func itSettlesWithoutAJumpOrAnOvershoot(hz: Double) {
        let p = Self.frames(SidebarTravel(started: 10), from: 10 + 1 / hz, hz: hz)
        let steps = zip([0] + p, p + [1]).map { $1 - $0 }
        #expect(steps.allSatisfy { $0 >= 0 && $0 < 8.5 / hz })
        #expect(p.last! > 0.97 && p.last! <= 1)
        #expect(Double(p.count) / hz > 0.28 && Double(p.count) / hz < 0.38)
    }

    /// A stall before the first frame plays the whole way, as #1957 asks of the curve.
    @Test func aLateFirstFrameStartsAtTheStart() {
        #expect(Self.frames(SidebarTravel(started: 10), from: 10.3, hz: 120).first! < 0.02)
    }

    /// Pressed again on the way, the edge goes on at the speed it had, turns, and ends in its place.
    @Test func turnedAroundItKeepsItsSpeed() {
        let hz = 120.0
        var out = SidebarTravel(started: 0)
        var last = 0.0, frame = 0.0
        for _ in 0..<12 { frame += 1 / hz; last = out.progress(atFrame: frame, interval: 1 / hz)! }
        let reached = 240 * last
        let before = 240 * (Design.Motion.settle.value(at: 12 / hz) - Design.Motion.settle.value(at: 11 / hz)) * hz
        let speed = out.handedOn(now: frame, covering: 240, way: -reached)
        #expect(speed < 0)
        let back = Self.frames(SidebarTravel(started: frame, velocity: speed), from: frame + 1 / hz, hz: hz)
        let x = back.map { reached * (1 - $0) }
        #expect(abs((x[0] - reached) * hz - before) < 0.25 * before)
        #expect(x.max()! > reached && x.max()! < 240)
        #expect(x.last! < 6 && x.last! > -1)
    }

    /// Held to a speed the spring stops at its place, and none after a slide that is over, never drew or has no way to go.
    @Test func theSpeedHandedOnIsHeld() {
        var t = SidebarTravel(started: 0)
        #expect(t.handedOn(now: 0.1, covering: 240, way: 100) == 0)
        _ = t.progress(atFrame: 0.1, interval: 1.0 / 60)
        #expect(t.handedOn(now: 0.18, covering: 240, way: 5) == 8)
        #expect(t.handedOn(now: 0.18, covering: 240, way: 0) == 0)
        #expect(t.handedOn(now: 2, covering: 240, way: -240) == 0)
        for v in [0.0, 4, 8] {
            let arrival = Design.Motion.settle.arrival(velocity: v)
            #expect(Design.Motion.settle.velocity(at: arrival, velocity: v) < 1.5)
        }
    }

    @Test func aTimedSlideAndReduceMotion() {
        #expect(SidebarTravel(started: 0, slide: 0.1).duration == 0.1)
        #expect(Self.frames(SidebarTravel(started: 0, slide: SidebarMotion.duration), from: 1.0 / 120, hz: 120).count == 31)
        var still = SidebarTravel(started: 0, velocity: 4, reduceMotion: true)
        #expect(still.duration == 0 && still.progress(atFrame: 0.01, interval: 0.01) == nil)
    }

    /// The version that takes over a movement is the shared spring when nothing moved, and its velocity is its slope.
    @Test func theSpringWithVelocityAgreesWithTheSpring() {
        for spring in [Design.Motion.quick, Design.Motion.settle, Design.Motion.lively] {
            for t in stride(from: 0.0, through: 0.6, by: 0.05) {
                #expect(abs(spring.value(at: t, velocity: 0) - spring.value(at: t)) < 1e-9)
                for v in [-10.0, 0, 5] where t > 0 {
                    let slope = (spring.value(at: t + 1e-5, velocity: v) - spring.value(at: t - 1e-5, velocity: v)) / 2e-5
                    #expect(abs(slope - spring.velocity(at: t, velocity: v)) < 1e-3)
                }
            }
            #expect(spring.velocity(at: 0, velocity: 3) == 3)
        }
    }
}
