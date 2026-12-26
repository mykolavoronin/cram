import CoreGraphics
import CraCore
import Foundation
import Testing

/// A pane bending into its picture beside Add.
struct PaneGenieTests {
    let genie = PaneGenie(pane: CGRect(x: 100, y: 50, width: 400, height: 800), picture: CGRect(x: 900, y: 860, width: 56, height: 22))

    @Test func startsAsThePaneAndEndsAsThePicture() {
        for depth in [0, 0.3, 1.0] {
            let start = genie.edge(depth: depth, time: 0), end = genie.edge(depth: depth, time: 1)
            #expect(start.left == 100 && start.right == 500 && abs(start.y - (850 - 800 * depth)) < 0.001)
            #expect(abs(end.left - 900) < 0.001 && abs(end.right - 956) < 0.001)
            #expect(abs(end.y - (882 - 22 * depth)) < 0.001)
        }
    }

    @Test func theEndByThePictureGoesFirst() {
        let near = genie.edge(depth: 0, time: 0.4), far = genie.edge(depth: 1, time: 0.4)
        #expect(near.left - 100 > 2 * (far.left - 100))
        #expect(near.width < far.width)
    }

    @Test func theStripsNeverCross() {
        for frame in 0...PaneGenie.frames {
            let time = Double(frame) / Double(PaneGenie.frames)
            let ys = (0...PaneGenie.strips).map { genie.edge(depth: Double($0) / Double(PaneGenie.strips), time: time).y }
            #expect(zip(ys, ys.dropFirst()).allSatisfy { $0 > $1 })
        }
    }

    @Test func aStripLandsOnItsTwoEdges() {
        let index = 12, time = 0.45, depths = PaneGenie.depths(strip: 12)
        let map = genie.projection(strip: index, time: time)
        let top = genie.edge(depth: depths.lowerBound, time: time), bottom = genie.edge(depth: depths.upperBound, time: time)
        let size = genie.size(strip: index), w = size.width / 2, h = size.height / 2
        for (corner, x, y) in [(CGPoint(x: -w, y: h), top.left, top.y), (CGPoint(x: w, y: h), top.right, top.y),
                               (CGPoint(x: -w, y: -h), bottom.left, bottom.y), (CGPoint(x: w, y: -h), bottom.right, bottom.y)] {
            let at = map.place(corner)
            #expect(abs(at.x - x) < 0.01 && abs(at.y - y) < 0.01)
        }
    }

    @Test func theStripsCoverThePaper() {
        let all = (0..<PaneGenie.strips).map { PaneGenie.depths(strip: $0) }
        #expect(all.first?.lowerBound == 0 && all.last?.upperBound == 1)
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.upperBound > $1.lowerBound })
    }

    @Test func thePaperGivesWayOnlyAtTheEnd() {
        #expect(PaneGenie.opacity(time: 0) == 1 && PaneGenie.opacity(time: 0.85) == 1)
        #expect(PaneGenie.opacity(time: 1) == 0)
    }
}
