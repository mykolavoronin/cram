import CoreGraphics

/// How a part icon's picture moves once under the pointer, on top of the tile's own lean. Every move ends where the
/// picture rests, so leaving early needs nothing undone. Sizes are on `PartIcon.board`, y down.
extension PartIcon {
    public enum Move: Equatable, Sendable {
        /// Springs home from this far off, turned by `degrees` and grown by `scale` about its pivot.
        case enter(dx: Double = 0, dy: Double = 0, degrees: Double = 0, scale: Double = 1)
        /// As `enter`, fading in on the way.
        case appear(dx: Double = 0, dy: Double = 0)
        /// Once round about its pivot.
        case spin
        /// Over once and back up, as a wound key turns.
        case flip
        /// Rings this far to either side.
        case shake(degrees: Double)
        /// Jumps, each this high.
        case hop([Double])
        /// Goes through these places, from and back to rest.
        case travel([CGPoint])
        /// Uncovered from its left end.
        case wipe
    }

    /// A move of the part with that name; `delay` is in seconds.
    public struct PartMove: Equatable, Sendable {
        public let part: String
        public let move: Move
        public let delay: Double
        init(_ part: String, _ move: Move, delay: Double = 0) { (self.part, self.move, self.delay) = (part, move, delay) }
    }

    /// In seconds; what springs takes the spring's time.
    public static let ringTime = 0.42, hopTime = 0.5, spinTime = 0.7, writeTime = 0.9, fadeTime = 0.2

    public var moves: [PartMove] {
        switch self {
        case .page: [PartMove("tab", .appear(dx: -9)), PartMove("sheet", .appear(dy: 7))]
        case .chat: [PartMove("answer", .enter(degrees: 4)), PartMove("dot1", .hop([2.6])), PartMove("dot2", .hop([2.6]), delay: 0.12),
                     PartMove("dot3", .hop([2.6]), delay: 0.24)]
        // The tip follows the writing down the page and comes home.
        case .note: [PartMove("pencil", .travel([CGPoint(x: -15, y: -17), CGPoint(x: 2, y: -18), CGPoint(x: -13, y: -8), CGPoint(x: 0, y: -9)])),
                     PartMove("writing", .wipe)]
        case .repeat: [PartMove("arrow", .spin), PartMove("bell1", .shake(degrees: 5)), PartMove("bell2", .shake(degrees: 5)),
                       PartMove("hammer", .shake(degrees: 16))]
        // The head and the face on it turn about one pivot, so they stay together; so do Add's sheet and its plus.
        case .task: [PartMove("key", .flip), PartMove("head", .enter(degrees: -3)), PartMove("eyes", .enter(degrees: -3)),
                     PartMove("arm", .shake(degrees: 14)), PartMove("tick", .wipe)]
        case .easel: [PartMove("stroke", .wipe), PartMove("dot", .enter(scale: 0.2), delay: 0.25)]
        case .add: [PartMove("sheet", .enter(dx: 9, dy: 2, degrees: 9)), PartMove("plus", .enter(dx: 9, dy: 2, degrees: 9))]
        }
    }
}
