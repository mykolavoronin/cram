@testable import CraCore
import Foundation
import Testing

/// The welcome window's sounds go with its large movements and with nothing else (Elena, 25 Dec 2026).
struct WelcomeSoundTests {
    @Test func onlyThePicturesMovementsSoundBetweenPages() {
        #expect(WelcomeSound.turning(from: .whole, to: .step) == .aside)
        #expect(WelcomeSound.turning(from: .step, to: .whole) == .home)
        #expect(WelcomeSound.turning(from: .whole, to: .tour) == .aside)
        // From step to step, and from chapter to chapter, nothing.
        #expect(WelcomeSound.turning(from: .step, to: .step) == nil && WelcomeSound.turning(from: .tour, to: .tour) == nil)
    }

    @Test func eachChaptersMovementHasItsOwn() {
        #expect(Set(WelcomeWindow.Chapter.allCases.map(WelcomeSound.trying)).count == WelcomeWindow.Chapter.allCases.count)
    }

    /// Every sound has its file in resources/music, and no file is left over.
    @Test func everySoundIsThere() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let files = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("resources/music").path)
        #expect(Set(files.filter { !$0.hasPrefix(".") }) == Set(WelcomeSound.allCases.map { $0.rawValue + ".mp3" }))
    }
}
