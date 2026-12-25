import AppKit
import CoreSpotlight

extension AppDelegate {
    func application(_ application: NSApplication, willContinueUserActivityWithType userActivityType: String) -> Bool {
        userActivityType == NSUserActivityTypeBrowsingWeb || userActivityType == CSSearchableItemActionType
    }

    func application(_ application: NSApplication, continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([NSUserActivityRestoring]) -> Void) -> Bool {
        // A tab or space picked in Spotlight (SpotlightIndexer).
        if userActivity.activityType == CSSearchableItemActionType {
            guard let identifier = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let target = SpotlightEntry.Target(identifier: identifier) else { return false }
            openFromSpotlight(target)
            return true
        }
        guard let url = HandoffPage.received(activityType: userActivity.activityType, webpage: userActivity.webpageURL) else { return false }
        // The normal external-link path also queues pages received before launch finishes.
        self.application(application, open: [url])
        return true
    }
}
