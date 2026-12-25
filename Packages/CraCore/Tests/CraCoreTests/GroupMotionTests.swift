import CraCore
import Foundation
import Testing

/// How a group on cards opens and closes (GroupMotion).
struct GroupMotionTests {
    /// Something that happens all day is quick and doesn't go past its place.
    @Test func itIsQuickAndDoesNotBounce() {
        #expect(GroupMotion.duration < 0.2)
        #expect(GroupMotion.curve.count == 4)
        #expect(GroupMotion.curve.allSatisfy { (0...1).contains($0) })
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
