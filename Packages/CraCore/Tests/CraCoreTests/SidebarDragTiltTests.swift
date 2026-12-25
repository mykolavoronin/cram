import CoreGraphics
import CraCore
import Testing

/// A dragged group leans (after the group drag on arc.net).
struct SidebarDragTiltTests {
    @Test func onlyGroupsOnCardsLean() {
        #expect(SidebarDragTilt.leans(folder: true, cards: true, reduceMotion: false))
        #expect(!SidebarDragTilt.leans(folder: false, cards: true, reduceMotion: false))
        #expect(!SidebarDragTilt.leans(folder: true, cards: false, reduceMotion: false))
        #expect(!SidebarDragTilt.leans(folder: true, cards: true, reduceMotion: true))
    }

    /// The leaning box's corners all lie in the frame, which keeps its middle, so the box stays under the pointer.
    @Test(arguments: [CGSize(width: 240, height: 38), CGSize(width: 240, height: 420)])
    func theFrameHoldsTheLeaningBox(size: CGSize) {
        let box = CGRect(origin: CGPoint(x: 10, y: -9), size: size)
        let frame = SidebarDragTilt.frame(box)
        #expect(abs(frame.midX - box.midX) < 0.001 && abs(frame.midY - box.midY) < 0.001)
        let lean = CGAffineTransform(translationX: box.midX, y: box.midY).rotated(by: SidebarDragTilt.degrees * .pi / 180)
            .scaledBy(x: SidebarDragTilt.scale, y: SidebarDragTilt.scale).translatedBy(x: -box.midX, y: -box.midY)
        let held = box.applying(lean)
        #expect(abs(held.width - frame.width) < 0.001 && abs(held.height - frame.height) < 0.001)
    }
}
