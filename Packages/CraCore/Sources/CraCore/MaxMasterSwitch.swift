import Foundation

/// The button beside "Enable Max" in Arc's Max pane. Arc keeps no switch of its own for it: the title follows how many
/// of the features are on ("Turn Off Max" with all of them, "Turn On All" with some, "Turn On Max" with none) and a
/// press sets every feature the same way.
public enum MaxMasterSwitch {
    public static func title(_ features: [Bool]) -> String {
        if !features.isEmpty, features.allSatisfy({ $0 }) { return L10n.tr("Turn Off Max") }
        return features.contains(true) ? L10n.tr("Turn On All") : L10n.tr("Turn On Max")
    }

    /// What every feature becomes when the button is pressed.
    public static func pressTurnsOn(_ features: [Bool]) -> Bool {
        features.isEmpty || !features.allSatisfy { $0 }
    }

    /// Arc fills the button in blue except when it turns Max off.
    public static func isEmphasised(_ features: [Bool]) -> Bool { pressTurnsOn(features) }

    /// What the "Enable Max" row says under its name: nothing while Apple Intelligence runs, otherwise why the button and
    /// every switch below it stay greyed. The reason stood only under the card's features, below the window's bottom
    /// edge, so the switches just looked broken (#1964).
    public static func reason(_ status: AppleIntelligenceStatus) -> String? {
        status == .available ? nil : status.explanation
    }

    /// The line under the features card: where Max runs while it can. A reason it can't is said once, at the top.
    public static func footnote(_ status: AppleIntelligenceStatus) -> String? {
        status == .available ? status.explanation : nil
    }

    // MARK: With an AI command-line tool (MaxEngine)

    /// The pane's introduction, naming what Max runs on.
    public static func intro(_ engine: MaxEngine) -> String {
        guard engine != .appleIntelligence else {
            return L10n.tr("Let Cra do more for you with Max, so you can do less. Power up your browsing with Apple Intelligence on this Mac and spend time on the things that matter — on or off screen.")
        }
        let name = engine.title
        return L10n.tr("Let Cra do more for you with Max, so you can do less. Power up your browsing with \(name) and spend time on the things that matter — on or off screen.")
    }

    /// What the "Runs on" row says under its name: why the picked tool can't answer, or which tools could be picked.
    public static func engineDetail(_ engine: MaxEngine, installed: Bool, anyInstalled: Bool, problem: MaxCLIError?) -> String? {
        guard engine != .appleIntelligence else {
            return anyInstalled ? nil : L10n.tr("Install Claude Code, Codex or Gemini CLI to use it here.")
        }
        return self.problem(engine, installed ? problem : .notInstalled)
    }

    /// One sentence for a tool's failure, nil without one.
    public static func problem(_ engine: MaxEngine, _ problem: MaxCLIError?) -> String? {
        let name = engine.title
        switch problem {
        case nil: return nil
        case .notInstalled: return L10n.tr("\(name) wasn’t found on this Mac.")
        case .signedOut: return L10n.tr("\(name) is signed out. Sign in to it in Terminal.")
        case .usageLimit: return L10n.tr("\(name) has reached its usage limit.")
        case .outdated: return L10n.tr("This version of \(name) is too old. Update it in Terminal.")
        case .modelUnavailable: return L10n.tr("\(name) can’t use this model. Choose another one.")
        case .timedOut: return L10n.tr("\(name) took too long to answer.")
        case .failed: return L10n.tr("\(name) couldn’t answer the last request.")
        }
    }

    /// The line under the features card while a tool answers: what leaves the Mac, and where to.
    public static func engineFootnote(_ engine: MaxEngine) -> String {
        let name = engine.title
        return L10n.tr("Runs on \(name) with your account. Page text, tab titles and file names Max works with are sent to its provider.")
    }
}
