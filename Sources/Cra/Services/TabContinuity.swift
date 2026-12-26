import Foundation

/// "Continue with this page from your iPhone?" on the Mac (`LastTab`, `ContinueTabQuestion` in CraCore). The page in
/// front goes into this Mac's own file in the sync folder as it changes and as Cra is left. When someone comes back to
/// Cra, or to a Mac left with Cra in front, the other devices' files are looked at, a few times over half a minute, as a
/// shared folder can be slow. Files are read and written off the main thread: iCloud Drive may have to fetch them.
@MainActor
final class TabContinuity {
    struct Page: Equatable { var address: String; var title: String; var offTheRecord: Bool }

    private let clock: Scheduler
    private let deviceID: String
    /// The sync folder, nil while nothing syncs, and Settings ▸ Sync's switch.
    private let folder: @MainActor () -> URL?
    private let isOn: @MainActor () -> Bool
    private let page: @MainActor () -> Page?
    /// Whether the question can be put up now; when not, the next look tries again.
    private let canAsk: @MainActor () -> Bool
    private let ask: @MainActor (LastTab) -> Void

    private var question = ContinueTabQuestion()
    private var isActive = false
    private var lastInput: Date?
    private var looks: [ScheduledWork] = []
    private var saveSoon: ScheduledWork?
    private var saved: (page: Page, at: Date)?
    private var reading: Task<Void, Never>?
    private var writing: Task<Void, Never>?

    init(clock: Scheduler, deviceID: String, folder: @escaping @MainActor () -> URL?, isOn: @escaping @MainActor () -> Bool,
         page: @escaping @MainActor () -> Page?, canAsk: @escaping @MainActor () -> Bool, ask: @escaping @MainActor (LastTab) -> Void) {
        self.clock = clock
        self.deviceID = deviceID
        self.folder = folder
        self.isOn = isOn
        self.page = page
        self.canAsk = canAsk
        self.ask = ask
    }

    func start(active: Bool) {
        clock.every(ContinueTabQuestion.writesAgainAfter) { [weak self] in
            guard let self, isActive, let lastInput,
                  clock.now.timeIntervalSince(lastInput) < ContinueTabQuestion.writesAgainAfter else { return }
            save()
        }
        appBecame(active: active)
    }

    func appBecame(active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if active {
            lastInput = clock.now
            cameBack()
        } else {
            question.left(at: clock.now)
            stopLooking()
            save()
        }
    }

    /// A key, a click or a scroll in Cra: after a while without, someone has come back to the Mac.
    func input() {
        let now = clock.now
        defer { lastInput = now }
        guard isActive, let lastInput, now.timeIntervalSince(lastInput) >= ContinueTabQuestion.awayAfter else { return }
        question.left(at: lastInput)
        cameBack()
    }

    /// Another page is in front. Written once it has stayed a moment, so a redirect or a quick switch through tabs isn't.
    func pageChanged() {
        saveSoon?.cancel()
        guard isActive else { return }
        saveSoon = clock.after(2) { [weak self] in self?.save() }
    }

    /// Settings ▸ Sync's switch: off, this Mac's file holds no page any more.
    func turned(on: Bool) {
        if on { return pageChanged() }
        saveSoon?.cancel()
        stopLooking()
        saved = nil
        write(.nothing(device: .mac, at: clock.now))
    }

    /// Waits for the reads and writes under way (tests).
    func settle() async {
        await reading?.value
        await writing?.value
    }

    // MARK: This Mac's page

    private func save() {
        saveSoon?.cancel()
        saveSoon = nil
        guard isOn(), let page = page() else { return }
        let now = clock.now
        if let saved, saved.page == page, now.timeIntervalSince(saved.at) < 10 { return }
        guard let tab = LastTab(address: page.address, title: page.title, device: .mac, offTheRecord: page.offTheRecord, usedAt: now) else { return }
        saved = (page, now)
        write(tab)
    }

    private func write(_ tab: LastTab) {
        let name = LastTab.fileName(device: deviceID)
        guard LastTab.isFileName(name), let folder = folder(), let data = tab.file else { return }
        // One after another, so an older page never lands over a newer one.
        let before = writing
        writing = Task.detached(priority: .utility) {
            await before?.value
            try? SettingsSyncService.coordinatedWrite(data, to: name, in: folder)
        }
    }

    // MARK: The others' pages

    private func cameBack() {
        stopLooking()
        looks = ContinueTabQuestion.looks.map { delay in clock.after(delay) { [weak self] in self?.look() } }
    }

    private func stopLooking() {
        looks.forEach { $0.cancel() }
        looks = []
    }

    private func look() {
        // A read still waiting for iCloud answers for this look too.
        guard isOn(), reading == nil, let folder = folder() else { return }
        let own = deviceID
        reading = Task.detached(priority: .userInitiated) { [weak self] in
            let tabs = Self.read(folder, own: own)
            await self?.found(tabs)
        }
    }

    nonisolated private static func read(_ folder: URL, own: String) -> [LastTab] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return LastTab.others(in: names, own: own).compactMap { name in
            // iCloud Drive brings the latest one now; an error everywhere else.
            try? FileManager.default.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(name))
            return SettingsSyncService.coordinatedRead(name, in: folder).flatMap(LastTab.init(file:))
        }
    }

    private func found(_ tabs: [LastTab]) {
        reading = nil
        guard isActive, isOn(), !looks.isEmpty, canAsk(),
              let tab = question.ask(tabs, showing: page()?.address, now: clock.now) else { return }
        stopLooking()
        CraLog.note("continue: asks about a page from the \(tab.device.rawValue)")
        ask(tab)
    }
}
