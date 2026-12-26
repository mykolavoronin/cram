@testable import CraCore
import Foundation
import Testing

/// Export All Easels… (Arc, Oct 2026): what the files are called and the page that shows them.
struct EaselExportTests {
    private func names(_ titles: [String]) -> [String] { EaselExport.entries(titles.map { (UUID(), $0) }).map(\.name) }

    @Test func filesAreNamedAfterTheEasels() {
        #expect(names(["Trip", "Ideas / 2026: \"new\""]) == ["Trip", "Ideas - 2026- -new-"])
        #expect(names(["", "  \n"]) == ["Untitled Easel", "Untitled Easel 2"])
        #expect(names(["../../etc", "...", "index"]) == ["-..-etc", "Easel", "Easel 2"])
        #expect(names([String(repeating: "a", count: 300)])[0].count == 80)
    }

    /// No easel's picture replaces another's: a Mac's disk tells no case apart, and a title can look like a number added.
    @Test func noTwoShareAName() {
        #expect(names(["Trip", "trip", "Trip 2", "TRIP"]) == ["Trip", "trip 2", "Trip 2 2", "TRIP 3"])
    }

    @Test func thePageShowsEveryEaselAndNothingFromElsewhere() {
        let entries = EaselExport.entries([(UUID(), "Q&A <b>"), (UUID(), "50% #1")])
        let page = EaselExport.page(entries)
        #expect(page.contains("<span>Q&amp;A &lt;b&gt;</span>"))
        #expect(page.contains("src=\"./Q%26A%20-b-.png\""))
        #expect(page.contains("href=\"./50%25%20%231.png\""))
        #expect(!page.contains("<b>"))
        #expect(!page.contains("http") && !page.contains("<script"))
    }

    #if os(macOS)
    /// A picture with a Mac attribute, as one saved from the web has, brings no "._" file into the zip.
    @Test func theZipHoldsNoHiddenMacFiles() throws {
        let fm = FileManager.default
        let place = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = place.appendingPathComponent("Easels", isDirectory: true), zip = place.appendingPathComponent("made.zip")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: place) }
        let picture = folder.appendingPathComponent("Trip.png")
        try Data("picture".utf8).write(to: picture)
        try #require(setxattr(picture.path, "com.example.from", "web", 3, 0, 0) == 0)
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = EaselExport.zipArguments(folder: folder, to: zip)
        try ditto.run()
        ditto.waitUntilExit()
        #expect(ditto.terminationStatus == 0)
        let made = try Data(contentsOf: zip)
        #expect(made.range(of: Data("Easels/Trip.png".utf8)) != nil)
        #expect(made.range(of: Data("._Trip.png".utf8)) == nil)
    }
    #endif
}
