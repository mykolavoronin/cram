import XCTest

/// More than one window, and a trackpad's gestures: the iPad only (`CRA_IOS_SIM="Cra iPad" scripts/ios.sh test
/// CraUITests/WindowTests`). Which window has which tabs is `MobileWindowsTests`.
final class WindowTests: BrowserTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "an iPhone has one window and no pointer")
    }

    /// A window left open comes back with the next test's launch, and iPadOS then shows its "hidden window" button over
    /// the bar.
    override func tearDown() {
        if UIDevice.current.userInterfaceIdiom == .pad { closeEveryWindow() }
    }

    /// The label of the window showing `title`'s page.
    private func window(showing title: String) -> XCUIElement {
        app.windows.containing(.staticText, identifier: title).firstMatch
    }

    /// "Open in New Window" on a link: its page is in a window of its own, and the page it was on has not gone anywhere.
    func testALinkOpensInANewWindow() {
        let target = "data:text/html,<title>Second</title><h1>Second</h1>".replacingOccurrences(of: " ", with: "/")
        launch(["-CraOpenURL", "data:text/html,<meta/name=viewport/content=width=device-width><title>First</title><h1>First</h1>"
                    + "<a style=font-size:40px href=\(target.replacingOccurrences(of: "<", with: "%3C").replacingOccurrences(of: ">", with: "%3E"))>Link</a>",
                "-CraSearch", "NO"])
        waitForPage("First")
        app.webViews.links["Link"].press(forDuration: 1.5)
        let row = app.buttons["link-menu-openInNewWindow"]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the link's menu offers a window")
        keep("ipad-link-menu")
        row.tap()
        waitForPage("Second")
        keep("ipad-link-window")
        XCTAssertFalse(app.textFields["search-field"].exists, "the new window shows the page, not the search over it")
    }

    /// "Open in New Window" on a tab's card: the tab leaves this window's row, and its page is in the new window.
    func testATabMovesToANewWindow() {
        launch(["-CraOpenURL", Self.page("First"), "-CraSearch", "NO"])
        waitForPage("First")
        openTab("Second")
        app.buttons["bar-tabs"].tap()
        let card = app.buttons["tab-card-1"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        waitForStillFrame(card)
        card.press(forDuration: 1.2)
        let action = app.buttons["Open in New Window"]
        XCTAssertTrue(action.waitForExistence(timeout: 5), "a held card offers its tab a window")
        keep("ipad-card-menu")
        action.tap()
        waitForPage("Second")
        keep("ipad-tab-window")
    }

    /// A lone tab has no menu: moving it would leave an empty window behind.
    func testALoneTabStays() {
        launch(["-CraOpenURL", Self.page("First"), "-CraSearch", "NO"])
        waitForPage("First")
        app.buttons["bar-tabs"].tap()
        let card = app.buttons["tab-card-0"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        waitForStillFrame(card)
        card.press(forDuration: 1.2)
        XCTAssertFalse(app.buttons["Open in New Window"].waitForExistence(timeout: 2))
    }

    /// A right click on a link opens Cra's menu by the link, as a long press does.
    func testARightClickOpensTheLinksMenu() {
        launch(["-CraOpenURL", "data:text/html,<meta/name=viewport/content=width=device-width><title>First</title><h1>First</h1>"
                    + "<a style=font-size:40px href=https://example.com/>Link</a>", "-CraSearch", "NO"])
        waitForPage("First")
        app.webViews.links["Link"].rightClick()
        XCTAssertTrue(app.buttons["link-menu-openInNewWindow"].waitForExistence(timeout: 5))
        keep("ipad-right-click")
    }

    /// Two fingers sideways on a trackpad move along the tab row.
    func testATrackpadMovesTheTabRow() {
        launch(["-CraOpenURL", Self.page("First"), "-CraSearch", "NO"])
        waitForPage("First")
        openTab("Second")
        openTab("Third")
        app.buttons["bar-tabs"].tap()
        let card = app.buttons["tab-card-0"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        waitForStillFrame(card)
        let before = card.frame.minX
        app.otherElements["tab-switcher"].firstMatch.scroll(byDeltaX: 300, deltaY: 0)
        waitForStillFrame(card)
        XCTAssertGreaterThan(card.frame.minX, before + 50, "the row followed the trackpad")
    }
}
