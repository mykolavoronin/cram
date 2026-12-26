import CoreGraphics
import CraCore
import Foundation
import Testing

/// A pane carried by its handle (after Dia's).
struct PaneLiftTests {
    let pane = CGRect(x: 400, y: 0, width: 400, height: 800)

    @Test func itShrinksUnderTheHandAndGrowsBack() {
        let lift = PaneLift(frame: pane, at: CGPoint(x: 420, y: 780), time: 5)
        #expect(abs(lift.hold.x - 0.05) < 0.001 && abs(lift.hold.y - 0.975) < 0.001)
        #expect(lift.size(at: 5) == 1)
        #expect(lift.size(at: 5.1) < 0.8)
        #expect(abs(lift.size(at: 5.2) - PaneLift.scale) < 0.001)
        #expect(abs(lift.size(at: 9) - PaneLift.scale) < 0.001)
        #expect(PaneLift.landed(0) == 0 && PaneLift.landed(PaneLift.land) == 1)
        // In its place the held point is where it was in the pane.
        let rest = lift.rest(in: pane.offsetBy(dx: -400, dy: 0))
        #expect(abs(rest.x - 20) < 0.001 && abs(rest.y - 780) < 0.001)
    }

    @Test func itSwingsWithItsFootBehindAndHangsStraightAtRest() {
        var lift = PaneLift(frame: pane, at: CGPoint(x: 420, y: 780), time: 0)
        var time = 0.0, x: CGFloat = 420
        func carry(_ speed: CGFloat, _ frames: Int) {
            for _ in 0..<frames {
                time += 1.0 / 60
                x += speed / 60
                lift.step(x: x, time: time)
            }
        }
        carry(-600, 20)
        #expect(lift.lean > 1.5 && lift.lean <= PaneLift.mostLean)
        carry(3000, 20)
        #expect(lift.lean < -2.5 && lift.lean >= -PaneLift.mostLean)
        carry(0, 40)
        #expect(abs(lift.lean) < 0.05)
    }

    @Test func aPaneTakenOutsideItsFrameIsHeldAtItsEdge() {
        let lift = PaneLift(frame: pane, at: CGPoint(x: 390, y: 900), time: 0)
        #expect(lift.hold == CGPoint(x: 0, y: 1))
    }

    @Test func onlyAMoveThatTurnsThePanesSaysSo() throws {
        let a = UUID(), b = UUID()
        let frames = [a: CGRect(x: 0, y: 0, width: 595, height: 800), b: CGRect(x: 605, y: 0, width: 595, height: 800)]
        var move = try #require(SplitPaneMove(pane: a, children: [a, b], data: SplitData(), frames: frames, area: CGRect(x: 0, y: 0, width: 1200, height: 800),
                                              stacking: true, grid: false, start: CGPoint(x: 20, y: 790)))
        #expect(!move.turns)
        _ = move.move(to: CGPoint(x: 900, y: 400))
        #expect(move.target == .place(b) && !move.turns)
        _ = move.move(to: CGPoint(x: 900, y: 40))
        #expect(move.target == .flip(first: false) && move.turns)
    }
}
