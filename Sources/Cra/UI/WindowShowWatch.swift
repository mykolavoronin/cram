import AppKit

/// Says when a view's window comes on screen, for what waits until then to build itself: a space's list and its
/// favorites (`stale`, #1077).
///
/// AppKit's notices alone miss a window. One shown while another app is in front never becomes main, and with the
/// display covered, locked or asleep its occlusion doesn't change either, so after a relaunch the sidebar could stay
/// without its rows until the space was switched (25 Dec 2026). `isVisible` itself changes however a window is shown.
@MainActor
final class WindowShowWatch {
    private var observers: [NSObjectProtocol] = []
    private var visible: NSKeyValueObservation?

    /// Calls `onShow` each time `window` may have come on screen: it can come more than once for one showing, and also
    /// when the window is already up. Replaces the window watched before; nil only stops watching that one.
    func watch(_ window: NSWindow?, onShow: @escaping @MainActor () -> Void) {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        visible = nil
        guard let window else { return }
        visible = window.observe(\.isVisible) { window, _ in
            MainActor.assumeIsolated { if window.isVisible { onShow() } }
        }
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didDeminiaturizeNotification, NSWindow.didBecomeMainNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { _ in
                MainActor.assumeIsolated { onShow() }
            })
        }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }
}
