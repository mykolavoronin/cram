import CraCore
import Foundation
import Testing

/// How a group on cards opens and closes (GroupMotion).
struct GroupMotionTests {
    /// The curve the rows, the card and the glyph share is the shared settle spring, within 2 %.
    @Test func theCurveIsTheSettleSpring() {
        let c = GroupMotion.curve
        for step in 0...40 {
            let x = Double(step) / 40
            // The Bézier's height at x, found by halving.
            var low = 0.0, high = 1.0
            for _ in 0..<40 {
                let m = (low + high) / 2, n = 1 - m
                if 3 * n * n * m * c[0] + 3 * n * m * m * c[2] + m * m * m < x { low = m } else { high = m }
            }
            let m = low, n = 1 - low
            let y = 3 * n * n * m * c[1] + 3 * n * m * m * c[3] + m * m * m
            #expect(abs(y - Design.Motion.settle.value(at: x * GroupMotion.duration)) < 0.02)
        }
    }

    @Test func rowsUnrollFurtherTheLowerTheyAre() {
        #expect(GroupMotion.unroll(0) == 6)
        #expect(GroupMotion.unroll(1) > GroupMotion.unroll(0))
        #expect(GroupMotion.unroll(50) == 26)
        #expect(GroupMotion.unroll(-1) == GroupMotion.unroll(0))
    }

    /// A closing group's rows are gone before the rows below have come far.
    @Test func foldedRowsLeaveFirst() {
        #expect(GroupMotion.foldFade < GroupMotion.duration / 2)
    }
}
