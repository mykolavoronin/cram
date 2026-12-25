import CraCore
import Foundation
import Testing

/// The version history the app shows, read from CHANGELOG.md.
struct VersionHistoryTests {
    private let text = """
    # History

    About this file.

    ## 1.10.0 (2027-02-03)

    Ten.

    ### New

    - **Notes.** Write. More. <!-- note.text -->
    - **Chat**

    ### Better

    - Faster.

    ## 1.9.0 (2027-01-02)

    Nine.

    ### Fixed

    - A crash.

    ## 1.0.0 (2026-12-25)

    First.

    ### New

    - **Tabs.** Here.

    ### Good to know

    - It is new.
    """
    private var history: VersionHistory { VersionHistory(text) }

    @Test func readsEveryVersion() {
        #expect(history.versions.map(\.version) == ["1.10.0", "1.9.0", "1.0.0"])
        let newest = history.versions[0]
        #expect(newest.day == "2027-02-03")
        #expect(newest.summary == "Ten.")
        #expect(newest.features == [.init(title: "Notes", text: "Write. More.", symbol: "note.text"),
                                    .init(title: "Chat", text: "", symbol: nil)])
        #expect(newest.lists.map(\.kind) == [.better])
        #expect(newest.lists[0].items == [.init(title: nil, text: "Faster.", symbol: nil)])
        #expect(history.versions[2].sections.map(\.kind.title) == ["New", "Good to know"])
        #expect(VersionHistory("").versions.isEmpty)
    }

    @Test func theDayIsWrittenInTheReadersLanguage() {
        #expect(history.versions[2].date(locale: Locale(identifier: "en_US")) == "December 25, 2026")
        #expect(history.versions[2].date(locale: Locale(identifier: "de_DE")) == "25. Dezember 2026")
        #expect(VersionNotes(version: "1.0.0", body: "").date() == "")
    }

    /// The GitHub release's text is the same notes, then how to install, which isn't a change.
    @Test func aGitHubReleaseReadsTheSame() {
        let notes = VersionNotes(version: "1.0.0", body: "First.\r\n\r\n### New\r\n\r\n- **Tabs.** Here.\r\n\r\n### Odd\r\n\r\n- Skipped.\r\n\r\n## Install\r\n\r\n### New\r\n- No.")
        #expect(notes.summary == "First.")
        #expect(notes.features == [.init(title: "Tabs", text: "Here.", symbol: nil)])
        #expect(notes.lists.isEmpty)
        #expect(VersionNotes(version: "1.0.0", body: "Download Cra.zip").sections.isEmpty)
    }

    @Test func opensEverythingSinceTheVersionBefore() {
        #expect(history.open(seen: "1.0.0", current: "1.10.0").map(\.version) == ["1.10.0", "1.9.0"])
        #expect(history.open(seen: "1.0.0", current: "1.9.0").map(\.version) == ["1.9.0"])
        #expect(history.open(seen: "1.10.0", current: "1.10.0").map(\.version) == ["1.10.0"])
        #expect(history.open(seen: nil, current: "1.9.0").map(\.version) == ["1.9.0"])
        #expect(history.open(seen: nil, current: "0.1.0").map(\.version) == ["1.10.0"], "a build without an entry shows the newest")
        #expect(VersionHistory("").open(seen: nil, current: "1.0.0").isEmpty)
    }

    @Test func opensByItselfOnlyForNewFeatures() {
        func opens(_ seen: String?, _ current: String, updated: Bool = true, onboarding: Bool = false) -> Bool {
            history.opensByItself(seen: seen, current: current, updated: updated, onboarding: onboarding)
        }
        #expect(opens("1.9.0", "1.10.0"))
        #expect(opens(nil, "1.10.0"), "the first release kept no version")
        #expect(opens("1.9.0", "1.10.0", updated: false), "installed by hand over the older one")
        #expect(!opens("1.0.0", "1.9.0"), "only fixes")
        #expect(!opens("1.10.0", "1.10.0", updated: false), "an ordinary launch")
        #expect(!opens(nil, "1.10.0", updated: false), "a first launch")
        #expect(!opens("1.10.0", "1.9.0", updated: false), "an older copy started again")
        #expect(!opens("1.9.0", "1.10.0", onboarding: true))
        #expect(!opens("1.10.0", "2.0.0"), "a version without an entry has nothing to show")
    }

    /// The app's own file: scripts/changelog.py checks its form, this that the app reads all of it.
    @Test func theAppsOwnHistoryReadsWhole() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../CHANGELOG.md")
        let text = try String(contentsOf: file, encoding: .utf8)
        let versions = VersionHistory(text).versions
        #expect(versions.last?.version == "1.0.0", "it begins with Cram's first release")
        #expect(versions.flatMap(\.sections).flatMap(\.items).count == text.split(separator: "\n").filter { $0.hasPrefix("- ") }.count)
        #expect(versions.allSatisfy { !$0.summary.isEmpty && !$0.date().isEmpty })
        #expect(versions.flatMap(\.features).allSatisfy { $0.title != nil && $0.symbol != nil && !$0.text.isEmpty })
    }
}
