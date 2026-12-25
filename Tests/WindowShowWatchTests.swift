import AppKit

/// WindowShowWatch, which tells the sidebar's lists that their window came on screen. The app here is never active, as
/// Cram isn't when another app is in front at its launch, so its window never becomes main; and no run loop turns, so
/// no occlusion notice comes, as with the display covered.
@main
enum WindowShowWatchTests {
    private static var checks = 0

    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        aWindowShownBehindAnotherAppIsSeen()
        aWindowLeftIsNotWatched()
        print("Window show watch: \(checks) checks passed")
    }

    // promise: crash-sidebar-empty-after-relaunch
    @MainActor
    private static func aWindowShownBehindAnotherAppIsSeen() {
        let window = makeWindow(), watch = WindowShowWatch()
        var shown = 0
        watch.watch(window) { if window.isVisible { shown += 1 } }
        check(shown == 0, "nothing before the window shows (\(shown))")
        window.orderFrontRegardless()
        check(window.isVisible && !window.isMainWindow, "the window is up and not main")
        check(shown > 0, "its showing was seen (\(shown))")
        window.orderOut(nil)
        let first = shown
        window.orderFrontRegardless()
        check(shown > first, "and seen again the next time (\(shown))")
        window.orderOut(nil)
    }

    @MainActor
    private static func aWindowLeftIsNotWatched() {
        let window = makeWindow(), watch = WindowShowWatch()
        var shown = 0
        watch.watch(window) { shown += 1 }
        watch.watch(nil) { shown += 1 }
        window.orderFrontRegardless()
        check(shown == 0, "a view out of its window hears nothing of it (\(shown))")
        window.orderOut(nil)
    }

    @MainActor
    private static func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 40, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        return window
    }

    private static func check(_ ok: Bool, _ what: String) {
        guard ok else {
            print("FAILED: \(what)")
            exit(1)
        }
        checks += 1
    }
}
