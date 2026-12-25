import AppKit
import CraCore
import QuartzCore
import SwiftUI

/// The pictures of shrunk panes (MinimizedPanes): what each looked like as it left the screen, for as long as Cra runs. After a
/// launch a pane has none, and its button shows a blank page under the site's icon until it is opened.
@MainActor
enum PanePictures {
    private static var pages: [UUID: NSImage] = [:]
    private static var buttons: [UUID: NSImage] = [:]

    static func keep(_ picture: NSImage?, of id: UUID) {
        pages[id] = picture
        buttons[id] = nil
    }

    /// The pane as it was last seen: its page now, or as it was folded. nil since the launch.
    static func page(_ id: UUID) -> NSImage? {
        (NSApp.delegate as? AppDelegate)?.runtime(for: id)?.snapshot ?? pages[id]
    }

    /// The button's picture, the same image until it changes.
    static func button(_ id: UUID) -> NSImage {
        if let kept = buttons[id] { return kept }
        let icon = TabIcons.icon(id)
        let image = draw(pages[id], icon: icon)
        // Kept once the site's icon is on hand; asked for again until then.
        if icon != nil { buttons[id] = image }
        return image
    }

    /// `picture` fills the page from its top, as a page is read, with `icon` on a small card over its corner.
    private static func draw(_ picture: NSImage?, icon: NSImage?) -> NSImage {
        NSImage(size: PanePicture.button, flipped: false) { rect in
            let page = NSRect(x: rect.maxX - PanePicture.size.width, y: rect.minY, width: PanePicture.size.width, height: PanePicture.size.height)
            let edge = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: PanePicture.radius).path(in: page.insetBy(dx: 0.5, dy: 0.5)).cgPath)
            NSGraphicsContext.saveGraphicsState()
            edge.addClip()
            NSColor.white.setFill()
            page.fill()
            if let picture, picture.size.width > 0, picture.size.height > 0 {
                let scale = max(page.width / picture.size.width, page.height / picture.size.height)
                let size = NSSize(width: picture.size.width * scale, height: picture.size.height * scale)
                picture.draw(in: NSRect(x: page.midX - size.width / 2, y: page.maxY - size.height, width: size.width, height: size.height))
            }
            NSGraphicsContext.restoreGraphicsState()
            NSColor.black.withAlphaComponent(PanePicture.edge).setStroke()
            edge.stroke()
            if let icon {
                TabIcons.drawCard(icon, in: NSRect(x: rect.minX, y: rect.maxY - PanePicture.badge, width: PanePicture.badge, height: PanePicture.badge))
            }
            return true
        }
    }
}

/// A pane's picture on its way between its place in the split and the bar, over everything in the window.
@MainActor
enum PaneFlight {
    private static var flights: [NSPanel] = []

    /// `from` and `to` in screen points. `fades`: the picture dissolves into the pane it becomes.
    static func launch(_ picture: NSImage, over window: NSWindow, from: NSRect, to: NSRect, radii: (from: CGFloat, to: CGFloat), fades: Bool) {
        let frame = window.frame
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        panel.contentView = view
        window.addChildWindow(panel, ordered: .above)

        let page = CALayer()
        page.contents = picture
        page.contentsGravity = .resizeAspectFill
        page.contentsScale = window.backingScaleFactor
        page.backgroundColor = .white
        page.masksToBounds = true
        page.cornerCurve = .continuous
        func place(_ rect: NSRect) -> (bounds: CGRect, position: CGPoint) {
            (CGRect(origin: .zero, size: rect.size), CGPoint(x: rect.midX - frame.minX, y: rect.midY - frame.minY))
        }
        let start = place(from), end = place(to)
        page.bounds = end.bounds
        page.position = end.position
        page.cornerRadius = radii.to
        page.opacity = fades ? 0 : 1
        view.layer?.addSublayer(page)

        func fly(_ keyPath: String, _ from: Any, _ to: Any) {
            let move = CASpringAnimation(keyPath: keyPath, spring: Design.Motion.settle)
            move.fromValue = from
            move.toValue = to
            move.duration = PanePicture.flight
            page.add(move, forKey: keyPath)
        }
        flights.append(panel)
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                window.removeChildWindow(panel)
                panel.orderOut(nil)
                flights.removeAll { $0 === panel }
            }
        }
        fly("bounds", NSValue(rect: start.bounds), NSValue(rect: end.bounds))
        fly("position", NSValue(point: start.position), NSValue(point: end.position))
        fly("cornerRadius", radii.from, radii.to)
        if fades {
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.6, 1]
            fade.duration = PanePicture.flight
            page.add(fade, forKey: "opacity")
        }
        CATransaction.commit()
    }

    /// `view` stays out of sight until the picture lands on it.
    static func hide(_ view: NSView) {
        let away = CAKeyframeAnimation(keyPath: "opacity")
        away.values = [0, 0, 1]
        away.keyTimes = [0, 0.85, 1]
        away.duration = PanePicture.flight
        view.layer?.add(away, forKey: "landing")
    }
}

extension MainWindowController {
    /// The pane shrinks to a picture beside Add, and the panes left take its room at once.
    func minimizeSplitPane(_ id: UUID) {
        guard let current = selectedTabID, store.shownPaneTabIDs(for: current).count > 1 else { return }
        photograph(id) { [weak self] picture in
            guard let self, let selected = self.selectedTabID else { return }
            let from = self.paneFrameOnScreen(id)
            PanePictures.keep(picture, of: id)
            guard self.store.minimizePane(id, selected: selected, window: self.windowID) else { return }
            self.refresh()
            CraLog.note("minimize pane: \(self.store.item(id)?.displayTitle ?? "?")")
            guard !ReduceMotion.isOn, let picture, let from, let window = self.window, let to = self.shell.picture(of: id) else { return }
            PaneFlight.launch(picture, over: window, from: from, to: to.frame, radii: (Design.Radius.menu, PanePicture.radius), fades: false)
            PaneFlight.hide(to.view)
        }
    }

    /// A click on the picture: the pane is back in its place, open, the picture growing into it.
    func restoreSplitPane(_ id: UUID) {
        let from = shell.picture(of: id)?.frame
        store.selectTab(id, window: windowID)
        refresh()
        CraLog.note("restore pane: \(store.item(id)?.displayTitle ?? "?")")
        shell.layoutSubtreeIfNeeded()
        guard !ReduceMotion.isOn, let from, let window, let to = paneFrameOnScreen(id) else { return }
        PaneFlight.launch(PanePictures.page(id) ?? PanePictures.button(id), over: window, from: from, to: to, radii: (PanePicture.radius, Design.Radius.menu), fades: true)
    }

    private func paneFrameOnScreen(_ id: UUID) -> NSRect? {
        guard let card = shell.card(for: id), let window = card.window else { return nil }
        return window.convertToScreen(card.convert(card.bounds, to: nil))
    }

    /// The pane as it looks now: a page's frame on screen, a note's or an easel's own drawing. nil when the page takes
    /// longer than `PanePicture.patience`, or has nothing to show.
    private func photograph(_ id: UUID, then done: @escaping (NSImage?) -> Void) {
        let isNative = store.item(id)?.tab.map { SpaceListView.nativeGlyph($0) != nil } ?? false
        if isNative || browsers.runtime(for: id) == nil {
            guard let place = shell.card(for: id)?.webArea, place.bounds.width > 0,
                  let rep = place.bitmapImageRepForCachingDisplay(in: place.bounds) else { return done(nil) }
            place.cacheDisplay(in: place.bounds, to: rep)
            let image = NSImage(size: place.bounds.size)
            image.addRepresentation(rep)
            return done(image)
        }
        var waiting = true
        let finish = { [weak self] in
            guard waiting else { return }
            waiting = false
            done(self?.browsers.runtime(for: id)?.snapshot)
        }
        browsers.captureSnapshot(id) { finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + PanePicture.patience) { finish() }
    }

    /// Scenarios: a pane shrunk or brought back as its buttons do it, and what shows then.
    func debugPanePicture(_ step: String) -> String {
        guard let open = selectedTabID else { return "no tab" }
        switch step {
        case "minimize": minimizeSplitPane(open)
        case "restore": if let last = store.minimizedPaneIDs(for: open).last { restoreSplitPane(last) }
        default: break
        }
        let now = selectedTabID ?? open
        let pictures = store.minimizedPaneIDs(for: now)
        return "\(shell.paneIDs.count) on screen, \(pictures.count) shrunk, \(pictures.filter { shell.picture(of: $0) != nil }.count) in the bar"
    }
}
