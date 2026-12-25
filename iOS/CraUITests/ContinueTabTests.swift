import CraCore
import XCTest

/// "Continue from your Mac?": the page a Mac left in the sync folder is offered as Cra opens, and this phone leaves its
/// own there. `-CraZoneDir` is the folder; the pages come from `iOS/Tests/popup_server.py` on loopback.
final class ContinueTabTests: BrowserTestCase {
    private var zone: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        zone = FileManager.default.temporaryDirectory.appendingPathComponent("cra-continue-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: zone, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let zone { try? FileManager.default.removeItem(at: zone) }
        try super.tearDownWithError()
    }

    private func leaveOnTheMac(_ address: String) throws {
        let tab = try XCTUnwrap(LastTab(address: address, title: "From the Mac", device: .mac, offTheRecord: false, usedAt: Date()))
        try XCTUnwrap(tab.file).write(to: zone.appendingPathComponent(LastTab.fileName(device: "studio")))
    }

    /// The question comes over the page with its title, Open opens it, and the phone leaves the page for the Mac in turn.
    func testThePageLeftOnTheMacOpensFromTheCard() throws {
        try leaveOnTheMac(fixtureBase + "/schemes")
        launch(["-CraOpenURL", fixtureBase + "/plain", "-CraSearch", "NO", "-CraZoneDir", zone.path])
        let open = app.buttons["continue-open"]
        XCTAssertTrue(open.waitForExistence(timeout: 20), "the page left on the Mac isn't offered")
        XCTAssertEqual(app.staticTexts["continue-question"].label, "Continue from your Mac?")
        XCTAssertEqual(app.staticTexts["continue-title"].label, "From the Mac")
        keep("continue-card")
        XCTAssertFalse(app.webViews.staticTexts["Scheme Links"].exists, "nothing opens by itself")
        open.tap()
        waitForPage("Scheme Links")
        XCTAssertFalse(open.exists)

        let mine = "last-tab-", mac = LastTab.fileName(device: "studio"), page = fixtureBase + "/schemes"
        let left = XCTNSPredicateExpectation(predicate: NSPredicate { [zone] _, _ in
            guard let zone, let names = try? FileManager.default.contentsOfDirectory(atPath: zone.path),
                  let name = names.first(where: { $0.hasPrefix(mine) && $0 != mac }),
                  let data = try? Data(contentsOf: zone.appendingPathComponent(name)) else { return false }
            return LastTab(file: data)?.url == page
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [left], timeout: 10), .completed, "the phone's page isn't left for the Mac")
    }

    /// It shows over the search sheet Cra opens with, and ✕ puts it away for good.
    func testTheCardShowsOverTheSearchSheetAndCloses() throws {
        try leaveOnTheMac(fixtureBase + "/schemes")
        launch(["-CraZoneDir", zone.path])
        XCTAssertTrue(app.textFields["search-field"].waitForExistence(timeout: 20))
        let close = app.buttons["continue-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        keep("continue-card-over-search")
        close.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: close)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed)
        sleep(4)
        XCTAssertFalse(close.exists, "asked once")
    }

    /// App Settings ▸ Continue from Other Devices off: nothing is offered, and nothing of this phone's is left.
    func testSwitchedOffNothingIsOfferedOrLeft() throws {
        try leaveOnTheMac(fixtureBase + "/schemes")
        let data = zone.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try #"{"hasSeenOnboarding": true, "asksToContinue": false}"#
            .write(to: data.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        app.launchArguments = ["-CraDataDir", data.path, "-CraOpenURL", fixtureBase + "/plain", "-CraSearch", "NO", "-CraZoneDir", zone.path]
        app.launch()
        waitForPage("Plain HTTP Fixture")
        sleep(6)
        XCTAssertFalse(app.buttons["continue-open"].exists)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: zone.path).filter { $0.hasPrefix("last-tab-") },
                       [LastTab.fileName(device: "studio")])
    }
}
