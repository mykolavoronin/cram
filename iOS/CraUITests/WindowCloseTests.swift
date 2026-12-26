import CraCore
import XCTest

/// The iPad's app switcher.
extension BrowserTestCase {
    private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    /// Cra's windows in the app switcher.
    var windowCards: XCUIElementQuery {
        springboard.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'card:dk.kildahl.cra:'"))
    }

    /// Up from the bottom edge, held in the middle.
    func openAppSwitcher() {
        let bottom = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.999))
        bottom.press(forDuration: 0.05, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)),
                     withVelocity: .slow, thenHoldForDuration: 1)
        _ = windowCards.firstMatch.waitForExistence(timeout: 10)
    }

    func waitForWindowCards(_ count: Int) -> Bool {
        let shown = NSPredicate { _, _ in self.windowCards.count == count }
        return XCTWaiter().wait(for: [expectation(for: shown, evaluatedWith: nil)], timeout: 10) == .completed
    }

    /// Swipes every window away, which quits Cra. From the Home Screen, so it starts the same wherever a test stopped.
    func closeEveryWindow() {
        guard app.state != .notRunning else { return }
        XCUIDevice.shared.press(.home)
        sleep(1)
        openAppSwitcher()
        for _ in 0..<5 where windowCards.count > 0 {
            let left = windowCards.count
            windowCards.firstMatch.swipeUp(velocity: .fast)
            _ = waitForWindowCards(left - 1)
        }
        XCUIDevice.shared.press(.home)
    }
}

/// Windows closed in the app switcher, on the iPad only: quitting keeps the tabs, and closing one of two windows puts
/// that window's tabs in the Archive (`MobileWindows.close`).
final class WindowCloseTests: BrowserTestCase {
    private var data: URL!

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone has one window")
        data = FileManager.default.temporaryDirectory.appendingPathComponent("cra-window-close-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        guard let data else { return }
        closeEveryWindow()
        try? FileManager.default.removeItem(at: data)
    }

    private func saved() throws -> MobileTabsDocument {
        try JSONDecoder().decode(MobileTabsDocument.self, from: Data(contentsOf: data.appendingPathComponent("tabs.json")))
    }

    /// Swiping the only window away is how people quit: both tabs are there at the next launch, and none in the Archive.
    func testQuittingKeepsTheTabs() throws {
        app.launchArguments = ["-CraDataDir", data.path, "-CraOpenURL", Self.page("First"), "-CraSearch", "NO"]
        app.launch()
        waitForPage("First")
        openTab("Second")
        openAppSwitcher()
        XCTAssertEqual(windowCards.count, 1, "one window")
        windowCards.firstMatch.swipeUp(velocity: .fast)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "swiping the only window away quits Cra")

        app.launchArguments = ["-CraDataDir", data.path, "-CraSearch", "NO"]
        app.launch()
        waitForPage("Second")
        app.buttons["bar-tabs"].tap()
        XCTAssertTrue(app.buttons["tab-card-1"].waitForExistence(timeout: 5), "both tabs are back")
        XCTAssertFalse(app.buttons["tab-card-2"].exists)
        keep("ipad-tabs-after-quitting")
        XCTAssertEqual(try saved().tabs.map(\.title), ["First", "Second"])
        XCTAssertEqual(try saved().archived.count, 0, "nothing went to the Archive")
    }

    /// The newer window closed: its tab is in the Archive, and the first window has its own tabs still.
    func testClosingTheNewWindowArchivesItsTab() throws {
        try closeOneOfTwoWindows(newer: true, archived: ["Third"], left: ["First", "Second"])
    }

    /// The first window closed: its tabs are in the Archive, and the newer window has its own still.
    func testClosingTheFirstWindowArchivesItsTabs() throws {
        try closeOneOfTwoWindows(newer: false, archived: ["First", "Second"], left: ["Third"])
    }

    private func closeOneOfTwoWindows(newer: Bool, archived: [String], left: [String]) throws {
        app.launchArguments = ["-CraDataDir", data.path, "-CraOpenURL", Self.page("First"), "-CraSearch", "NO"]
        app.launch()
        waitForPage("First")
        openTab("Second")
        openTab("Third")
        app.buttons["bar-tabs"].tap()
        let card = app.buttons["tab-card-2"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        waitForStillFrame(card)
        card.press(forDuration: 1.2)
        let action = app.buttons["Open in New Window"]
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.tap()
        waitForPage("Third")
        sleep(3)
        openAppSwitcher()
        keep("ipad-two-windows")
        XCTAssertEqual(windowCards.count, 2, "two windows")
        // The switcher has the window used last on top, the other below it.
        let windows = windowCards.allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
        windows[newer ? 0 : 1].swipeUp(velocity: .fast)
        XCTAssertTrue(waitForWindowCards(1), "one window is left")
        windowCards.firstMatch.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        let archives = NSPredicate { _, _ in (try? self.saved().archived.map(\.title).sorted()) == archived }
        let done = XCTWaiter().wait(for: [expectation(for: archives, evaluatedWith: nil)], timeout: 10)
        keep(newer ? "ipad-after-closing-the-new-window" : "ipad-after-closing-the-first-window")
        XCTAssertEqual(done, .completed, "the closed window's tabs are in the Archive")
        XCTAssertEqual(try saved().tabs.map(\.title), left, "the other window's tabs are untouched")
        // And as the app shows it. Swiping the front window away can end Cra, and iPadOS then starts it again for the
        // other one without the test's data folder, so it is opened on that folder here.
        if newer {
            app.launchArguments = ["-CraDataDir", data.path, "-CraSearch", "NO"]
            app.launch()
            waitForPage(left[left.count - 1])
        }
        if !app.buttons["bar-settings"].exists { app.buttons["bar-tabs"].tap() }
        XCTAssertTrue(app.buttons["tab-card-\(left.count - 1)"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tab-card-\(left.count)"].exists)
        app.buttons["bar-settings"].tap()
        XCTAssertTrue(app.buttons["settings-archive"].waitForExistence(timeout: 5))
        app.buttons["settings-archive"].tap()
        for title in archived {
            XCTAssertTrue(app.buttons["archive-row-\(title)"].waitForExistence(timeout: 5), "the Archive lists \(title)")
        }
        keep(newer ? "ipad-archive-new-window" : "ipad-archive-first-window")
    }
}
