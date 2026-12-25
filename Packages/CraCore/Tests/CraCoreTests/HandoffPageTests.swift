import CraCore
import Foundation
import Testing

/// What Cra hands off to an iPhone (GitHub #745): the front page's web address, never an incognito window's.
struct HandoffPageTests {
    @Test(.bug("https://github.com/crabrowser/cra/issues/745"))
    func aWebPageIsOfferedToOtherDevices() {
        #expect(HandoffPage.url(for: "https://github.com/VictorKildahl/cra/issues/745", offTheRecord: false)?.absoluteString
            == "https://github.com/VictorKildahl/cra/issues/745")
        #expect(HandoffPage.url(for: "http://127.0.0.1:8080/page.html?n=1", offTheRecord: false)?.host == "127.0.0.1")
        #expect(HandoffPage.url(for: "HTTPS://Example.com/", offTheRecord: false) != nil)
    }

    @Test func handoffKeepsEscapesInFilteredPages() {
        let address = "https://example.org/items?filter[]=red%20blue&sku=A%26B#tab|one%2Ftwo"
        #expect(HandoffPage.url(for: address, offTheRecord: false)?.absoluteString
            == "https://example.org/items?filter%5B%5D=red%20blue&sku=A%26B#tab%7Cone%2Ftwo")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/745"))
    func pagesAnIPhoneCantOpenAndIncognitoOnesStayOnTheMac() {
        #expect(HandoffPage.url(for: "https://example.com/", offTheRecord: true) == nil)
        for address in ["chrome://settings", "cra://newtab", "file:///Users/x/a.html", "data:text/html,hi", "about:blank",
                        "chrome-extension://abc/popup.html", "", "https://", "not a url"] {
            #expect(HandoffPage.url(for: address, offTheRecord: false) == nil, "\(address)")
        }
    }

    @Test func aPageFromAnotherDeviceOpensHere() {
        let page = URL(string: "https://example.org/a%20b?q=1#part")!
        #expect(HandoffPage.received(activityType: NSUserActivityTypeBrowsingWeb, webpage: page) == page)
        #expect(HandoffPage.received(activityType: "com.example.other", webpage: page) == nil)
        #expect(HandoffPage.received(activityType: NSUserActivityTypeBrowsingWeb, webpage: nil) == nil)
        for address in ["file:///etc/hosts", "cra://voice", "https:/missing-host", "javascript:alert(1)"] {
            #expect(HandoffPage.received(activityType: NSUserActivityTypeBrowsingWeb, webpage: URL(string: address)) == nil, "\(address)")
        }
    }

    @Test func theActivityCarriesTheTabsTitle() {
        let page = URL(string: "https://example.org/news")!
        #expect(HandoffPage.title(" Today's news\n", of: page) == "Today's news")
        #expect(HandoffPage.title("  ", of: page) == "example.org")
    }
}
