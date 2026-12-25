import XCTest

/// Browse for Me from another app's share sheet, the offer to translate, a held link's preview and calendar files: Arc
/// Search's, missing here until December 2026.
final class ArcSearchGapsTests: BrowserTestCase {
    // MARK: Browse for Me from the share sheet

    /// Text the share extension was given is browsed for as Cra comes to the front.
    func testSharedTextIsBrowsedFor() {
        launch(["-CraOpenURL", Self.page("First"), "-CraSearch", "NO", "-CraFakeModel", "YES", "-CraFakeShareText", "pizza ovens"])
        XCTAssertTrue(app.webViews.staticTexts["About pizza ovens"].waitForExistence(timeout: 30), "the question's Browse for Me page")
        keep("shared-text-browsed")
    }

    // MARK: The offer to translate

    private static let french = "data:text/html,<meta name=viewport content=width=device-width><title>Marche</title><h1>Marche</h1>"
        + "<p>Le marche de la ville ouvre tous les matins sauf le dimanche. Les habitants viennent acheter du pain, des fruits et des "
        + "legumes frais. Dans les petites rues voisines, les cafes servent le petit dejeuner et les enfants jouent sur la place.</p>"

    func testAForeignPageIsOfferedInTheReadersLanguage() {
        launch(["-CraOpenURL", Self.french, "-CraSearch", "NO", "-CraFakeTranslate", "YES"])
        waitForPage("Marche")
        let question = app.staticTexts["translate-offer-question"]
        XCTAssertTrue(question.waitForExistence(timeout: 10), "a French page on an English phone")
        XCTAssertEqual(question.label, "Translate from French?")
        let bar = app.buttons["bar-menu"].frame
        XCTAssertLessThanOrEqual(question.frame.maxY, bar.minY + 1, "over the bar, not on it")
        keep("translate-offer")
        app.buttons["translate-offer-translate"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 3))
        app.buttons["bar-menu"].tap()
        app.buttons["menu-row-displayOptions"].tap()
        let row = app.buttons["menu-row-translate"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, "Show Original", "the page was translated")
    }

    func testNeverTranslateEndsTheOffers() {
        launch(["-CraOpenURL", Self.french, "-CraSearch", "NO", "-CraFakeTranslate", "YES"])
        waitForPage("Marche")
        let more = app.buttons["translate-offer-more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        XCTAssertTrue(app.buttons["Always Translate French"].waitForExistence(timeout: 5))
        keep("translate-offer-menu")
        app.buttons["Never Translate French"].tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 3))
        app.buttons["bar-menu"].tap()
        XCTAssertTrue(app.buttons["menu-reload"].waitForExistence(timeout: 5))
        app.buttons["menu-reload"].tap()
        XCTAssertFalse(more.waitForExistence(timeout: 5), "loaded again, it isn't offered")
    }

    func testAPageInThePhonesLanguageIsNotOffered() {
        let english = "data:text/html,<title>Market</title><h1>Market</h1><p>The town market opens every morning except on Sunday. People come "
            + "to buy bread, fruit and fresh vegetables. In the small streets nearby the cafes serve breakfast and children play in the square.</p>"
        launch(["-CraOpenURL", english, "-CraSearch", "NO", "-CraFakeTranslate", "YES"])
        waitForPage("Market")
        XCTAssertFalse(app.staticTexts["translate-offer-question"].waitForExistence(timeout: 4))
    }

    // MARK: A held link's preview

    /// The fixture server's page, over the menu's address and rows; a tap on it opens the link.
    func testAHeldLinkShowsItsPage() {
        let page = "data:text/html,<meta name=viewport content=width=device-width><title>First</title><h1>First</h1>"
            + "<a href=\(fixtureBase)/picture style=font-size:48px;padding:24px>Read later</a>"
        launch(["-CraOpenURL", page, "-CraSearch", "NO"])
        waitForPage("First")
        let link = app.webViews.links["Read later"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.press(forDuration: 1.5)
        let preview = app.images["link-menu-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "value == 'Picture'"), evaluatedWith: preview)
        waitForExpectations(timeout: 10)
        XCTAssertLessThan(preview.frame.maxY, app.staticTexts["link-menu-address"].frame.minY)
        let share = app.buttons["link-menu-share"]
        XCTAssertTrue(app.windows.firstMatch.frame.contains(share.frame), "every row stays on screen")
        keep("link-preview")
        preview.tap()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 3))
        waitForPage("Picture")
    }

    /// Only a web page is loaded for a preview.
    func testALinkThatIsNoWebPageHasNoPreview() {
        let page = "data:text/html,<meta name=viewport content=width=device-width><title>First</title><h1>First</h1>"
            + "<a href=data:text/plain,hello style=font-size:48px;padding:24px>Read later</a>"
        launch(["-CraOpenURL", page, "-CraSearch", "NO"])
        waitForPage("First")
        app.webViews.links["Read later"].press(forDuration: 1.5)
        XCTAssertTrue(app.buttons["link-menu-open"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.images["link-menu-preview"].exists)
    }

    // MARK: Calendar files

    private func openCalendarFile(_ base64: String) {
        launch(["-CraOpenURL", "data:text/html,<meta name=viewport content=width=device-width><title>Event</title><h1>Event</h1>"
                    + "<a href=data:text/calendar;base64,\(base64) download=invite style=font-size:40px>Add to calendar</a>", "-CraSearch", "NO"])
        waitForPage("Event")
        app.webViews.links["Add to calendar"].tap()
    }

    /// One event opens the calendar's own editor with it filled in, with no permission asked.
    func testACalendarFileWithOneEventOpensTheEditor() {
        openCalendarFile("QkVHSU46VkNBTEVOREFSDQpWRVJTSU9OOjIuMA0KQkVHSU46VkVWRU5UDQpTVU1NQVJZOkRlbnRpc3QNCkRUU1RBUlQ6MjAyNzAxMTJUMDkwMDAwWg0KRFVSQVRJT046UFQxSA0KRU5EOlZFVkVOVA0KRU5EOlZDQUxFTkRBUg0K")
        XCTAssertTrue(app.navigationBars["New Event"].waitForExistence(timeout: 15), app.debugDescription)
        keep("calendar-one-event")
        XCTAssertFalse(app.buttons["download-toast"].exists)
    }

    func testACalendarFileWithSeveralEventsAsksOnce() {
        // Asked anew: answered by an earlier run, the note comes and goes while the prompt is looked for.
        app.resetAuthorizationStatus(for: .calendar)
        openCalendarFile("QkVHSU46VkNBTEVOREFSDQpWRVJTSU9OOjIuMA0KQkVHSU46VkVWRU5UDQpTVU1NQVJZOk1hdGNoIG9uZQ0KRFRTVEFSVDoyMDI3MDExMlQwOTAwMDBaDQpEVVJBVElPTjpQVDFIDQpFTkQ6VkVWRU5UDQpCRUdJTjpWRVZFTlQNClNVTU1BUlk6TWF0Y2ggdHdvDQpEVFNUQVJUOjIwMjcwMTE5VDA5MDAwMFoNCkRVUkFUSU9OOlBUMUgNCkVORDpWRVZFTlQNCkVORDpWQ0FMRU5EQVINCg0K")
        let alert = app.alerts["Add 2 events to your calendar?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        XCTAssertTrue(alert.staticTexts["Match one\nMatch two"].exists)
        keep("calendar-several-events")
        alert.buttons["Add All"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Add Events Only", "Allow", "OK"] {
            let allow = springboard.buttons[title].firstMatch
            if allow.waitForExistence(timeout: 3) { allow.tap(); break }
        }
        let toast = app.buttons["calendar-toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 10))
        XCTAssertEqual(toast.label, "Added 2 events")
    }

    /// An event at a time Cra can't tell stays a download rather than going in at a wrong one.
    func testACalendarFileInAnUnknownZoneIsADownload() {
        openCalendarFile("QkVHSU46VkNBTEVOREFSDQpCRUdJTjpWRVZFTlQNClNVTU1BUlk6T2RkDQpEVFNUQVJUO1RaSUQ9Tm93aGVyZToyMDI3MDExMlQwOTAwMDANCkVORDpWRVZFTlQNCkVORDpWQ0FMRU5EQVINCgoK")
        XCTAssertTrue(app.buttons["download-toast"].waitForExistence(timeout: 10))
    }
}
