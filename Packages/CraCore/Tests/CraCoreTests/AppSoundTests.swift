@testable import CraCore
import Foundation
import Testing

@Suite struct AppSoundTests {
    @Test func aRunOfClosesSoundsOnce() {
        var policy = AppSoundPolicy()
        #expect(policy.file(for: .tabClosed, enabled: true, busy: false, uptime: 10) == "close-1")
        // Each close keeps the run going, also past the time after the first.
        for t in [10.3, 10.7, 11.2] { #expect(policy.file(for: .tabClosed, enabled: true, busy: false, uptime: t) == nil) }
        #expect(policy.file(for: .tabClosed, enabled: true, busy: false, uptime: 11.9) == "close-2")
    }

    @Test func closesNeverRepeatAVersion() {
        var policy = AppSoundPolicy()
        let heard = (0..<5).map { policy.file(for: .tabClosed, enabled: true, busy: false, uptime: Double($0)) }
        #expect(heard == ["close-1", "close-2", "close-3", "close-4", "close-1"])
    }

    @Test func silentWhenOffOrDuringSoundOrACall() {
        var policy = AppSoundPolicy()
        #expect(policy.file(for: .taskDone, enabled: false, busy: false, uptime: 1) == nil)
        #expect(policy.file(for: .taskDone, enabled: true, busy: true, uptime: 2) == nil)
        // What stayed silent doesn't hold back the next one.
        #expect(policy.file(for: .taskDone, enabled: true, busy: false, uptime: 2.01) == "done")
    }

    @Test func twoAtOnceMakeOne() {
        var policy = AppSoundPolicy()
        #expect(policy.file(for: .tabSnoozed, enabled: true, busy: false, uptime: 5) == "snooze")
        #expect(policy.file(for: .downloadFinished, enabled: true, busy: false, uptime: 5.1) == nil)
        #expect(policy.file(for: .downloadFinished, enabled: true, busy: false, uptime: 5.2) == "download")
    }

    @Test(arguments: [(1, "close-1"), (2, "clear-2"), (4, "clear-4"), (5, "clear-5"), (40, "clear-5")])
    func clearTapsOnceARow(rows: Int, file: String) {
        var policy = AppSoundPolicy()
        #expect(policy.file(for: .todayCleared(rows: rows), enabled: true, busy: false, uptime: 1) == file)
    }

    @Test func debugNames() {
        #expect(AppSound(debugName: "ready") == .answerReady)
        #expect(AppSound(debugName: "close") == .tabClosed)
        #expect(AppSound(debugName: "clear-3") == .todayCleared(rows: 3))
        #expect(AppSound(debugName: "clear-0") == nil && AppSound(debugName: "beep") == nil)
    }

    /// Every sound has its file in resources/sounds, and no file is left over.
    @Test func everySoundHasItsFile() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let files = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("resources/sounds").path)
        #expect(Set(files) == Set(AppSound.allFiles.map { $0 + ".wav" }))
    }
}
