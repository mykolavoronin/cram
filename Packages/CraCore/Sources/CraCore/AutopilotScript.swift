import Foundation

/// The stand-in for the AI tool in scenarios (CRA_TIDY_FAKE_MODEL=1): the task is its own script, steps joined by " ; ", taken in
/// turn. "click Send", "fill Name = Ada", "open <address>", "scroll", "wait", "ask <question>", "done <answer>". It finds a
/// control's ref by its name in the question, as the real tool has to.
public enum AutopilotScript {
    public struct NoStep: Error {}

    public static func answer(_ prompt: String) throws -> AutopilotAction {
        guard let task = part(prompt, "TASK (from the person):\n", "\n\nTODAY"),
              let done = part(prompt, "own words):\n", "\n\n<<<PAGE") ?? part(prompt, "own words):\n", "\n\nOnly ") else { throw NoStep() }
        let taken = done.split(separator: "\n").compactMap { line in line.split(separator: ".").first.flatMap { Int($0) } }.last ?? 0
        let steps = task.components(separatedBy: " ; ")
        guard steps.indices.contains(taken) else { return AutopilotAction(.fail, text: "The script is over") }
        let words = steps[taken].split(separator: " ", maxSplits: 1).map(String.init)
        let rest = words.count > 1 ? words[1] : ""
        guard let kind = words.first.flatMap(AutopilotAction.Kind.init(rawValue:)) else { throw NoStep() }
        func ref(_ name: String) -> String? {
            prompt.split(separator: "\n").first { $0.contains("“\(name)”") && !$0.contains("asked the person") && $0.first == "e" }?
                .split(separator: " ").first.map(String.init)
        }
        switch kind {
        case .click: return AutopilotAction(.click, ref: ref(rest) ?? "e0")
        case .fill, .choose:
            let halves = rest.components(separatedBy: " = ")
            return AutopilotAction(kind, ref: ref(halves[0]) ?? "e0", text: halves.last)
        default: return AutopilotAction(kind, text: rest)
        }
    }

    /// The time of a repeating task, likewise: "daily 08:30 <task>", anything else has none.
    public static func request(_ prompt: String) -> AutopilotRequest {
        let sentence = prompt.components(separatedBy: "The sentence:\n").last ?? ""
        let words = sentence.split(separator: " ", maxSplits: 2).map(String.init)
        guard words.count == 3, words[0] == "daily" else { return AutopilotRequest(name: "", task: sentence, repeats: .unclear) }
        return AutopilotRequest(name: "Fixture schedule", task: words[2], repeats: .daily, time: words[1])
    }

    private static func part(_ text: String, _ from: String, _ to: String) -> String? {
        guard let start = text.range(of: from), let end = text.range(of: to, range: start.upperBound..<text.endIndex) else { return nil }
        return String(text[start.upperBound..<end.lowerBound])
    }
}
