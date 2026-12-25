import Foundation

/// How an answer's words come in: a soft edge moves over the text as it arrives, quicker the more is waiting, so a tool that
/// writes in bursts still reads as one even flow.
public struct ChatReveal: Equatable, Sendable {
    /// The characters over which the text goes from clear to full.
    public static let softness: Double = 28
    /// Characters a second at the least, and the time in which whatever waits would be caught up with.
    public static let pace: Double = 90, catchUp: Double = 0.45
    /// The longest frame counted: after a stall the text goes on, it doesn't jump.
    static let longestFrame: Double = 0.1

    /// Where the text is still wholly clear, in UTF-16 units of the shown text.
    public private(set) var edge: Double = 0

    public init() {}

    /// An answer read from its file, or with Reduce Motion: all there at once.
    public static func whole(_ length: Int) -> ChatReveal {
        var reveal = ChatReveal()
        reveal.edge = Double(length) + softness
        return reveal
    }

    /// `length`: what has arrived. While more may come the edge waits at its end; `finished` lets it run past.
    public mutating func advance(_ elapsed: Double, length: Int, finished: Bool) {
        let end = Double(length) + (finished ? Self.softness : 0)
        guard edge < end else { return }
        let frame = min(max(0, elapsed), Self.longestFrame)
        edge = min(end, edge + max(Self.pace, (end - edge) / Self.catchUp) * frame)
    }

    public func isDone(length: Int) -> Bool { edge >= Double(length) + Self.softness }

    /// How much of the character at `index` shows, 0 to 1.
    public func alpha(at index: Int) -> Double {
        min(1, max(0, (edge - Double(index)) / Self.softness))
    }

    /// How much of `text` to lay out: up to the end of the word the edge is in, so no word starts on one line and
    /// jumps to the next as its letters come.
    public func laidOut(_ text: NSString) -> Int {
        var at = min(text.length, max(0, Int(edge.rounded(.up))))
        while at < text.length {
            guard let scalar = Unicode.Scalar(text.character(at: at)), CharacterSet.whitespacesAndNewlines.contains(scalar) else { at += 1; continue }
            break
        }
        return at
    }

    /// The characters not yet full, of the `laidOut` ones.
    public func fading(_ laidOut: Int) -> Range<Int> {
        let start = min(laidOut, max(0, Int((edge - Self.softness).rounded(.down))))
        return start..<laidOut
    }
}
