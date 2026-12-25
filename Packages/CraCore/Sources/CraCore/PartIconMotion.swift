import CoreGraphics

/// How a part icon's drawing moves once under the pointer, on top of the tile's own lean. Every move ends where the
/// drawing rests, so leaving early needs nothing undone. Sizes are on `PartIcon.grid`, y down.
extension PartIcon {
    public enum Move: Equatable, Sendable {
        /// Springs home from this far off, turned by `degrees` and grown by `scale` about its pivot.
        case enter(dx: Double = 0, dy: Double = 0, degrees: Double = 0, scale: Double = 1)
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
    public static let ringTime = 0.42, hopTime = 0.5, spinTime = 0.7, writeTime = 0.9

    public var moves: [PartMove] {
        switch self {
        case .page: [PartMove("sun", .enter(dx: -7, dy: 15))]
        case .chat: [PartMove("question", .enter(scale: 0.9)), PartMove("answer", .enter(degrees: 5)), PartMove("dots", .hop([3, 2]))]
        // The tip goes to the last line's start, along it, and home.
        case .note: [PartMove("pencil", .travel([CGPoint(x: -17, y: -11), CGPoint(x: -4, y: -13)])), PartMove("writing", .wipe)]
        case .repeat: [PartMove("arrow", .spin), PartMove("bells", .shake(degrees: 4)), PartMove("hammer", .shake(degrees: 16))]
        case .task: [PartMove("key", .flip), PartMove("head", .enter(degrees: -5)), PartMove("eyes", .enter(degrees: -5)),
                     PartMove("arm", .shake(degrees: 14))]
        case .easel: [PartMove("stroke", .wipe), PartMove("dot", .enter(scale: 0.2), delay: 0.25)]
        case .add: [PartMove("sheet", .enter(dx: 9, dy: 2, degrees: 9))]
        }
    }
}
